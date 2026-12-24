import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/client_auth.dart';
import '../../api/gtt_sync_client.dart';
import '../../api/models/answered_user.dart';
import '../../api/models/bundle.dart';
import '../../api/models/changes_page.dart';
import '../../capture/queue/draft_submitted_signal.dart';
import '../../connections/active_client.dart';
import '../../connections/connection_gate.dart';
import '../../issues/issues_cache.dart';
import '../../issues/issues_state.dart';
import '../../issues/missing_issues.dart';
import '../../issues/sync_status.dart';
import '../../net/connectivity.dart';
import '../../storage/documents.dart';

/// The on-disk cache for the active connection's issues; null while nothing
/// is connected. One file per connection, so switching instances never
/// shows another instance's data.
final issuesCacheProvider = FutureProvider.autoDispose<IssuesCache?>((
  ref,
) async {
  final connectionId = ref.watch(activeConnectionIdProvider);
  if (connectionId == null) {
    return null;
  }
  final documents = await ref.watch(documentsDirectoryProvider.future);
  return IssuesCache(IssuesCache.fileFor(documents, connectionId));
});

final issuesProvider =
    AsyncNotifierProvider.autoDispose<IssuesNotifier, IssuesState>(
      IssuesNotifier.new,
    );

/// The issues to work with outside the list itself: null until those of the
/// signed-in account are there, where [issuesProvider] may still have the ones
/// from before.
final currentIssuesProvider = Provider.autoDispose<IssuesState?>((ref) {
  // While a list is loading, a new owner alone does not change the state of
  // [issuesProvider], so nobody would be told.
  ref
    ..watch(activeConnectionIdProvider)
    ..watch(signedInUserIdProvider)
    ..watch(activeSignInProvider);
  ref.watch(issuesProvider);
  return ref.watch(issuesProvider.notifier).current;
});

/// Whose list it is. The sign-in tells accounts apart that nobody could read.
typedef _Owner = ({String? connectionId, int? accountId, int signIn});

class IssuesNotifier extends AsyncNotifier<IssuesState> {
  static const _maxFeedPages = 20;

  /// How often the change feed is polled while the store is alive. The feed
  /// is cursor-based and usually returns an empty page, so keeping the map
  /// and list fresh costs one small request per interval.
  static const autoRefreshInterval = Duration(minutes: 1);

  /// The feed holds back changes until they are this old and a bit, so that
  /// none can slip in behind the cursor. A change made here is therefore not
  /// in the first answer after it.
  static const feedDelay = Duration(seconds: 12);

  /// How far the first cursor reaches back: the server's clock is known to
  /// the second, and reading a change twice does no harm.
  static const _cursorMargin = Duration(minutes: 1);

  /// Starts over with each build: ids mean something else on another instance.
  MissingIssues _missing = MissingIssues();

  /// Full loads that make up for what the feed leaves out keep this distance.
  static const _completeInterval = Duration(minutes: 10);
  DateTime? _completeAfter;

  bool _refreshing = false;

  /// The account to compare with when the session does not know its own;
  /// looked up once, see [_lookUpAccount].
  int? _lookedUp;

  /// The session that was asked: a late answer must not count for another.
  GttSyncClient? _lookedUpWith;

  late ConnectionGate _gate;

  /// Captured at build time: every later write goes to THIS connection's
  /// file, even if the active connection changes mid-request.
  IssuesCache? _cache;
  _Owner? _owner;

  /// What was shown when the [_owner] changed. Riverpod keeps it as the value
  /// until there is a new one, also when loading that fails.
  IssuesState? _leftOver;

  /// The list of the account that is signed in now, or null without one.
  IssuesState? get current {
    final held = state.value;
    return identical(held, _leftOver) ? null : held;
  }

  /// [Notifier.ref] is always the one of the latest build, also in a request
  /// that began before the user switched the connection. So whatever awaits an
  /// answer takes the ref it began with: that one is no longer mounted then,
  /// and the answer must not touch the list of the other connection.
  @override
  Future<IssuesState> build() async {
    final ref = this.ref;
    _gate = ref.watch(connectionGateProvider);
    _missing = MissingIssues();
    _completeAfter = null;
    final timer = Timer.periodic(autoRefreshInterval, (_) => _autoRefresh());
    // Coming back to the app is the moment fresh data matters most.
    final lifecycle = AppLifecycleListener(onResume: _autoRefresh);
    Timer? catchUp;
    ref.onDispose(() {
      timer.cancel();
      catchUp?.cancel();
      lifecycle.dispose();
    });
    // Back online: sync right away instead of waiting out the interval.
    ref.listen(isOnlineProvider, (wasOnline, online) {
      if (wasOnline == false && online) {
        _autoRefresh();
      }
    });
    // A draft landing on the server means this list is out of date. Watching
    // the queue's signal is the subscriber half of that: the queue announces,
    // and the store decides for itself to reload.
    ref.watch(draftSubmittedProvider);
    final client = ref.watch(activeClientProvider);
    final account = ref.read(signedInUserIdProvider);
    final owner = (
      connectionId: ref.watch(activeConnectionIdProvider),
      accountId: account,
      signIn: ref.read(activeSignInProvider),
    );
    if (owner != _owner) {
      _leftOver = state.value;
      _owner = owner;
    }
    final cache = await ref.watch(issuesCacheProvider.future);
    if (ref.mounted) {
      _cache = cache;
    }

    // Cache first: a restart — online or offline — starts from the last
    // known state, and the change feed catches up from its cursor (one
    // small request) instead of a full bundle reload.
    final cached = await cache?.load(accountId: account);
    if (cached != null && !ref.mounted) {
      return cached.state;
    }
    if (cached != null) {
      final syncedAt = cached.syncedAt;
      if (syncedAt != null) {
        _restoreSyncTime(ref, syncedAt);
      }
      // Assigned before scheduling, so the catch-up's state.value guard
      // sees the cached data instead of racing this build's completion.
      state = AsyncData(cached.state);
      // Catch up through the feed right away; the poll's own guards handle
      // offline and backgrounded states.
      unawaited(Future.microtask(_autoRefresh));
      // This is also how the list picks up what the user just changed.
      catchUp = Timer(feedDelay, _autoRefresh);
      return cached.state;
    }

    // The cursor is taken before the bundle loads: the feed is at-least-once
    // and applied idempotently, so overlap is safe while a gap would not be.
    final asked = DateTime.now();
    final Bundle bundle;
    try {
      bundle = await client.bundle();
      await _requireOwnView(client, bundle.user, account, removes: false);
      // Catch-all on purpose: a server payload with an unexpected shape
      // throws TypeError, which is an Error rather than an Exception, and
      // would otherwise skip past this and leave the menu reporting a
      // healthy sync while the store sat in AsyncError.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      _recordSync(ref, healthy: false);
      rethrow;
    }
    _recordSync(ref, healthy: true);
    final fresh = IssuesState.fromBundle(
      bundle,
      cursor: _cursorAt(client, asked),
      loadedAt: asked,
    );
    if (ref.mounted) {
      await _persist(fresh, owner);
    }
    return fresh;
  }

  /// Incremental refresh through the change feed. Throws on failure so a
  /// pull-to-refresh can surface the problem while the shown data stays.
  Future<void> refresh() async {
    final ref = this.ref;
    if (state.isLoading) {
      // The list is still the one from before, maybe of another connection.
      await future;
      return;
    }
    final current = this.current;
    if (current == null) {
      ref.invalidateSelf();
      return;
    }
    final client = ref.read(activeClientProvider);
    final owner = _owner;
    final account = ref.read(signedInUserIdProvider);
    try {
      var next = current;
      var pages = 0;
      Set<int>? visible;
      var incomplete = false;
      while (true) {
        final ChangesPage page;
        try {
          page = await client.changes(
            since: next.cursor,
            // The id set rides along once per refresh, on the first page.
            knownIds: pages == 0,
          );
        } on DioException catch (error) {
          final status = error.response?.statusCode ?? 0;
          if (status >= 400 && status < 500) {
            // The server rejected the cursor (a cache older than what the
            // feed retains): a fresh bundle replaces state and cursor, so
            // polls do not retry a dead cursor forever.
            await _reloadFromBundle(ref, client);
            return;
          }
          rethrow;
        }
        // Every page, removing or not: the cursor of another account's view
        // would skip the changes that account cannot see.
        await _requireOwnView(
          client,
          page.user,
          account,
          removes: next.wouldRemove(page),
        );
        // The user can have switched the connection while a page is in flight;
        // its result is then nobody's business.
        if (!ref.mounted) {
          return;
        }
        visible ??= page.knownIds;
        next = next.applyPage(page);
        pages += 1;
        if (!page.more) {
          incomplete =
              visible != null &&
              _missing.needReload(
                visible: visible,
                held: next.byId.keys,
                now: DateTime.now(),
              );
          break;
        }
        if (pages >= _maxFeedPages) {
          break;
        }
      }
      state = AsyncData(next);
      _recordSync(ref, healthy: true);
      await _persist(next, owner);
      if (ref.mounted &&
          (incomplete ||
              next.lacksProject ||
              next.needsFullLoad(DateTime.now()))) {
        await _complete(ref, client);
      }
      // Same reasoning as build(): a malformed page must not leave the
      // status claiming health.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      _recordSync(ref, healthy: false);
      rethrow;
    }
  }

  /// Best effort: a failed cache write must never take down a successful
  /// sync (the next one retries anyway). Writes go through the cache
  /// captured at build time, so they stay bound to their connection.
  /// Saved as the list of the [owner] that asked for it: another one can have
  /// signed in by the time the answer is here.
  Future<void> _persist(IssuesState state, _Owner? owner) async {
    final cache = _cache;
    final connectionId = owner?.connectionId;
    if (cache == null || connectionId == null) {
      return;
    }
    try {
      await _gate.write(
        connectionId,
        signIn: owner?.signIn,
        () => cache.save(
          state,
          syncedAt: DateTime.now(),
          accountId: owner?.accountId,
        ),
      );
    } on Exception catch (error) {
      debugPrint('Issues cache write failed (ignored): $error');
    }
  }

  /// Where the feed starts after a full load that was [asked] for at that
  /// device time. It has to be on the server's clock: with a device clock
  /// that runs ahead, changes in between would never be seen. So it is worked
  /// out after the answer, which tells the server's time.
  String _cursorAt(GttSyncClient client, DateTime asked) =>
      client.toServerTime(asked).subtract(_cursorMargin).toIso8601String();

  /// Loads everything again because the feed leaves something out. What the
  /// feed did bring is shown by now, so a failure here can wait, and does:
  /// for a large instance this is not a small request.
  Future<void> _complete(Ref ref, GttSyncClient client) async {
    final now = DateTime.now();
    if (_completeAfter?.isAfter(now) ?? false) {
      return;
    }
    _completeAfter = now.add(_completeInterval);
    try {
      await _reloadFromBundle(ref, client);
      if (ref.mounted && !(state.value?.lacksProject ?? true)) {
        _completeAfter = null;
      }
    } on DioException catch (error) {
      debugPrint('Could not complete the issue list: $error');
    }
  }

  /// Throws unless an answer shows what the signed-in [account] may see.
  ///
  /// The server says so in [answered]. Where it does not, it is asked who is
  /// signed in, but only when the answer [removes] issues from the list. A
  /// session that does not know its account has to find out first: until then
  /// not even the cursor of the answer may be used.
  Future<void> _requireOwnView(
    GttSyncClient client,
    AnsweredUser? answered,
    int? account, {
    required bool removes,
  }) async {
    if (answered != null && !answered.loggedIn) {
      throw const SignInExpiredException();
    }
    if (answered == null) {
      if (removes) {
        await client.signedInUserId();
      }
      return;
    }
    if (answered.id != (account ?? await _lookUpAccount(client, answered))) {
      throw const OtherAccountException();
    }
  }

  /// The account behind [client]. Where the server does not tell, it is the
  /// one of the first answer, so that a later answer for another is noticed.
  Future<int?> _lookUpAccount(
    GttSyncClient client,
    AnsweredUser answered,
  ) async {
    if (!identical(_lookedUpWith, client)) {
      final id = await client.signedInUserId() ?? answered.id;
      // Another refresh can have asked at the same time; its answer stands.
      if (!identical(_lookedUpWith, client)) {
        _lookedUp = id;
        _lookedUpWith = client;
      }
    }
    return _lookedUp;
  }

  /// Replaces state and cursor from a fresh bundle: the recovery for a
  /// cursor the server no longer accepts, and for what the feed cannot tell.
  Future<void> _reloadFromBundle(Ref ref, GttSyncClient client) async {
    if (!ref.mounted) {
      return;
    }
    final asked = DateTime.now();
    final owner = _owner;
    final account = ref.read(signedInUserIdProvider);
    final bundle = await client.bundle();
    if (!ref.mounted) {
      return;
    }
    final ids = {for (final issue in bundle.issues) issue.summary.id};
    await _requireOwnView(
      client,
      bundle.user,
      account,
      removes: ids.isEmpty || (state.value?.holdsOther(ids) ?? false),
    );
    if (!ref.mounted) {
      return;
    }
    _missing.reloaded(held: ids);
    final fresh = IssuesState.fromBundle(
      bundle,
      cursor: _cursorAt(client, asked),
      loadedAt: asked,
    );
    state = AsyncData(fresh);
    _recordSync(ref, healthy: true);
    await _persist(fresh, owner);
  }

  /// Data served from disk shows how old it is: the cached last-sync time
  /// lands in the menu until a live sync updates it.
  void _restoreSyncTime(Ref ref, DateTime syncedAt) {
    Future.microtask(() {
      if (!ref.mounted) {
        return;
      }
      final status = ref.read(syncStatusProvider);
      // Never move an already-live status backwards.
      if (status.lastSyncAt == null || status.lastSyncAt!.isBefore(syncedAt)) {
        ref.read(syncStatusProvider.notifier).recordSuccess(syncedAt);
      }
    });
  }

  /// The periodic poll: quiet by design — the shown data stays on failure,
  /// and the outcome lands in the sync status for the shell's menu. An
  /// offline device skips the attempt entirely (no battery spent on doomed
  /// requests, and no scary failure state for an expected situation), as
  /// does a backgrounded app.
  Future<void> _autoRefresh() async {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (_refreshing ||
        !ref.mounted ||
        state.isLoading ||
        !ref.read(isOnlineProvider) ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }
    _refreshing = true;
    try {
      await refresh();
      // A fire-and-forget timer callback has nobody above it to catch, so
      // Error must not escape either (an unhandled async error otherwise).
      // ignore: avoid_catches_without_on_clauses
    } catch (error, stack) {
      debugPrint('Issues auto-refresh failed: $error\n$stack');
    } finally {
      _refreshing = false;
    }
  }

  /// Records into a foreign provider, which is not allowed synchronously
  /// during build; the microtask defers past initialization, and the
  /// mounted check covers a store torn down in the meantime.
  void _recordSync(Ref ref, {required bool healthy}) {
    Future.microtask(() {
      if (!ref.mounted) {
        return;
      }
      final status = ref.read(syncStatusProvider.notifier);
      healthy ? status.recordSuccess(DateTime.now()) : status.recordFailure();
    });
  }
}
