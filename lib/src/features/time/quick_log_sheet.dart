import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../api/client_errors.dart';
import '../../api/models/project_schema.dart';
import '../../connections/active_client.dart';
import '../../connections/connection_manager.dart';
import '../../time/time_entry_logger.dart';
import '../../time/timers_notifier.dart';
import '../../time/unanswered_time_entry.dart';
import '../../time/unanswered_time_entry_store.dart';
import '../../widgets/error_text.dart';
import '../capture/capture_providers.dart';
import 'time_providers.dart';
import 'unanswered_notice.dart';

/// Opens the quick-log sheet for an issue. Prefills the hours from the
/// issue's timer when one exists; a successful log removes that timer.
/// Recording time must be cheaper than not recording it: with the defaults
/// (prefilled hours, project-default activity, today) the common case is
/// open, submit.
Future<void> showQuickLogSheet(
  BuildContext context, {
  required int issueId,
  required int projectId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: _QuickLogSheet(issueId: issueId, projectId: projectId),
    ),
  );
}

class _QuickLogSheet extends ConsumerStatefulWidget {
  const _QuickLogSheet({required this.issueId, required this.projectId});

  final int issueId;
  final int projectId;

  @override
  ConsumerState<_QuickLogSheet> createState() => _QuickLogSheetState();
}

class _QuickLogSheetState extends ConsumerState<_QuickLogSheet> {
  late final TextEditingController _hours;
  final _comment = TextEditingController();
  int? _activityId;
  late DateTime _spentOn;
  bool _submitting = false;
  String? _error;

  /// An entry of this issue that the server has not confirmed. It can only be
  /// sent again as it is, so the form shows it without letting it change.
  UnansweredTimeEntry? _unanswered;

  /// The entry that the form corrects, because it is not on the server. It
  /// stays stored until the corrected one is sent.
  UnansweredTimeEntry? _replaces;
  bool _looking = true;

  ActiveConnection? get _session =>
      ref.read(connectionManagerProvider).value?.active;

  bool get _locked => _submitting || _unanswered != null;

  @override
  void initState() {
    super.initState();
    final timer = ref
        .read(timersProvider.notifier)
        .timerFor(ref.read(activeConnectionIdProvider), widget.issueId);
    final now = DateTime.now().toUtc();
    final elapsed = timer?.elapsed(now) ?? Duration.zero;
    final hours = elapsed == Duration.zero
        ? ''
        : _hoursOf(elapsed).toStringAsFixed(2);
    _hours = TextEditingController(text: hours);
    _spentOn = (timer?.startedAt ?? now).toLocal();
    unawaited(_findUnanswered());
  }

  Future<void> _findUnanswered() async {
    final connectionId = ref.read(activeConnectionIdProvider);
    UnansweredTimeEntry? found;
    try {
      final store = await ref.read(unansweredTimeEntryStoreProvider.future);
      found = connectionId == null
          ? null
          : await store.find(
              connectionId,
              widget.issueId,
              accountId: _session?.currentUser?.id,
            );
      // Unreadable storage must not keep anyone from logging time.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      debugPrint('Could not look for unanswered time entries: $error');
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _looking = false;
      if (found != null) {
        _show(found);
      }
    });
    // Closed and opened again while the request is still on its way.
    if (found != null) {
      if (ref.read(timeEntryLoggerProvider).running(found)
          case final Future<TimeEntryResult> request) {
        await _finish(() => request);
      }
    }
  }

  void _show(UnansweredTimeEntry entry) {
    _unanswered = entry;
    final payload = entry.payload;
    _hours.text = '${payload['hours'] ?? ''}';
    _comment.text = payload['comments'] as String? ?? '';
    _activityId = (payload['activity_id'] as num?)?.toInt();
    _spentOn =
        DateTime.tryParse(payload['spent_on'] as String? ?? '') ?? _spentOn;
  }

  /// Opens the form again after an entry that is not on the server. Logging it
  /// closes the timer, so time tracked since the first attempt has to be in.
  void _unlock(UnansweredTimeEntry entry) {
    _unanswered = null;
    final timer = ref
        .read(timersProvider.notifier)
        .timerFor(entry.connectionId, entry.issueId);
    final total = timer?.elapsed(ref.read(clockProvider)()) ?? Duration.zero;
    // None of the time on another timer is in the entry. On the same one, a
    // few seconds are only the time it took to come here.
    final sameTimer = timer?.id == entry.timerId;
    final since = sameTimer ? total - (entry.timed ?? Duration.zero) : total;
    if (sameTimer
        ? since >= const Duration(minutes: 1)
        : since > Duration.zero) {
      final hours = (entry.payload['hours'] as num?)?.toDouble() ?? 0;
      _hours.text = (hours + _hoursOf(since)).toStringAsFixed(2);
    }
  }

  /// Rounded up to the minute, so a just-started timer never logs zero.
  static double _hoursOf(Duration time) => (time.inSeconds / 60).ceil() / 60;

  /// The user looked on the server, and the entry [isThere] or not. When
  /// the sheet [hasForm], one that is not there can be corrected. Without it
  /// the entry just ends, and its time stays on the timer.
  Future<void> _resolve(
    UnansweredTimeEntry entry, {
    required bool isThere,
    required bool hasForm,
  }) async {
    if (!isThere && hasForm) {
      setState(() {
        _unlock(entry);
        _replaces = entry;
        _error = null;
      });
      return;
    }
    final l10n = AppLocalizations.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final logger = ref.read(timeEntryLoggerProvider);
      if (!isThere) {
        await logger.discard(entry);
      } else if (!await logger.confirm(entry)) {
        _announce(
          messenger,
          l10n.timeTimerKept(widget.issueId),
          important: true,
        );
      }
      container.invalidate(myTimeSummaryProvider);
      if (mounted) {
        Navigator.pop(context);
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() => _error = errorText(l10n, error));
      }
    }
  }

  @override
  void dispose() {
    _hours.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _sendAgain(UnansweredTimeEntry entry) async {
    final session = _session;
    await _finish(
      () async => session == null
          ? throw NotConnectedError()
          : ref.read(timeEntryLoggerProvider).repeat(session, entry),
    );
  }

  Future<void> _submit(TimeEntrySection section) async {
    final l10n = AppLocalizations.of(context);
    final hours = double.tryParse(_hours.text.trim().replaceAll(',', '.'));
    if (hours == null || hours <= 0) {
      setState(() => _error = l10n.timeHoursInvalid);
      return;
    }
    final logger = ref.read(timeEntryLoggerProvider);
    // The entry and the timer it closes belong to this connection, also when
    // the user has switched by the time the answer comes.
    final session = _session;
    final activityId = _activityIn(section);
    await _finish(() async {
      if (session == null) {
        throw NotConnectedError();
      }
      return logger.log(
        session,
        issueId: widget.issueId,
        projectId: widget.projectId,
        payload: {
          'hours': hours,
          'activity_id': ?activityId,
          'spent_on': _spentOn.toIso8601String().split('T').first,
          if (_comment.text.trim().isNotEmpty) 'comments': _comment.text.trim(),
        },
        replaces: _replaces,
      );
    });
  }

  /// The chosen activity, or the default. An entry from earlier can name one
  /// that is gone.
  int? _activityIn(TimeEntrySection section) =>
      section.activities.any((activity) => activity.id == _activityId)
      ? _activityId
      : section.defaultActivity?.id;

  /// The results whose timer the user was told about. A sheet that was closed
  /// and one opened since can wait for the same one.
  static final _warned = Expando<bool>();

  /// Says something that outlives this sheet; for longer when it is
  /// [important], because the user has to remember it.
  static void _announce(
    ScaffoldMessengerState messenger,
    String text, {
    required bool important,
  }) {
    if (messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(text),
          duration: Duration(seconds: important ? 12 : 4),
        ),
      );
    }
  }

  /// Waits for [request] and shows what came of it.
  Future<void> _finish(Future<TimeEntryResult> Function() request) async {
    final l10n = AppLocalizations.of(context);
    // The sheet can be gone when the answer comes.
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await request();
      container.invalidate(myTimeSummaryProvider);
      final timerKept = result.timerKept;
      if (timerKept ? _warned[result] == null : mounted) {
        _warned[result] = true;
        final text = switch (result.outcome) {
          TimeEntryOutcome.logged => l10n.timeLogged,
          TimeEntryOutcome.goneSince => l10n.timeLoggedButGone,
        };
        _announce(
          messenger,
          timerKept ? '$text\n${l10n.timeTimerKept(widget.issueId)}' : text,
          important: timerKept,
        );
      }
      if (mounted) {
        Navigator.pop(context);
      }
    } on TimeEntryUnansweredException catch (failure) {
      if (mounted) {
        setState(() {
          _show(failure.entry);
          _error = unansweredCause(l10n, failure.cause);
        });
      }
      // Server-side validation and connectivity failures both land here;
      // the sheet stays open so nothing typed is lost.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      if (mounted) {
        setState(() {
          // The server refused it, so nothing is stored any more and the user
          // can correct it. With any other error an unconfirmed entry stays.
          if (error is DioException) {
            _replaces = null;
            if (_unanswered case final entry?) {
              _unlock(entry);
            }
          }
          _error = l10n.timeLogFailed(errorText(l10n, error));
        });
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final schema = ref.watch(projectSchemaProvider(widget.projectId));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: schema.when(
        loading: () => const Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: CircularProgressIndicator(),
          ),
        ),
        // An unconfirmed entry can be settled without the project's data.
        error: (error, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.timeLogFailed(errorText(l10n, error))),
            if (_unanswered case final entry?)
              ..._settling(l10n, entry, hasForm: false)
            else if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(error),
            ],
          ],
        ),
        data: (data) => _looking
            ? const Center(child: CircularProgressIndicator())
            : _form(l10n, data.timeEntry),
      ),
    );
  }

  /// What can be done about [entry], under the form or in its place.
  List<Widget> _settling(
    AppLocalizations l10n,
    UnansweredTimeEntry entry, {
    required bool hasForm,
  }) {
    final logger = ref.read(timeEntryLoggerProvider);
    final session = ref.watch(connectionManagerProvider).value?.active;
    final canRepeat = logger.canRepeat(session, entry);
    return [
      const SizedBox(height: 16),
      if (entry.notSent) ...[
        // Not certain any more while it is being sent.
        if (!_submitting)
          NotSentNotice(
            canRepeat: canRepeat,
            canChange: hasForm,
            onDropped: () => _resolve(entry, isThere: false, hasForm: hasForm),
          ),
      ] else
        UnansweredNotice(
          canRepeat: canRepeat,
          movedFrom: logger.movedFrom(session, entry),
          onResolved: _submitting
              ? null
              : (isThere) =>
                    _resolve(entry, isThere: isThere, hasForm: hasForm),
        ),
      ..._sending(
        l10n.timeSendAgainButton,
        canRepeat ? () => _sendAgain(entry) : null,
      ),
    ];
  }

  /// The error, if any, and the button that sends.
  List<Widget> _sending(String label, VoidCallback? onPressed) => [
    if (_error != null) ...[
      const SizedBox(height: 12),
      Text(
        _error!,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ],
    const SizedBox(height: 20),
    FilledButton(
      onPressed: _submitting ? null : onPressed,
      child: _submitting
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    ),
  ];

  Widget _form(AppLocalizations l10n, TimeEntrySection section) {
    final unanswered = _unanswered;
    // A locked form shows what was sent, even if that is no longer offered.
    final activityId = unanswered == null ? _activityIn(section) : _activityId;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.timeLogTitle, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _hours,
                enabled: !_locked,
                autofocus: _hours.text.isEmpty,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(labelText: l10n.timeHoursLabel),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: InkWell(
                onTap: _locked
                    ? null
                    : () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _spentOn,
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null && mounted) {
                          setState(() => _spentOn = picked);
                        }
                      },
                child: InputDecorator(
                  decoration: InputDecoration(labelText: l10n.timeSpentOnLabel),
                  child: Text(_spentOn.toIso8601String().split('T').first),
                ),
              ),
            ),
          ],
        ),
        if (section.activities.isNotEmpty) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: section.activities.any((a) => a.id == activityId)
                ? activityId
                : null,
            decoration: InputDecoration(labelText: l10n.timeActivityLabel),
            items: [
              for (final activity in section.activities)
                DropdownMenuItem(
                  value: activity.id,
                  child: Text(activity.name),
                ),
            ],
            onChanged: _locked
                ? null
                : (value) => setState(() => _activityId = value),
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _comment,
          enabled: !_locked,
          decoration: InputDecoration(labelText: l10n.timeCommentLabel),
        ),
        if (unanswered != null)
          ..._settling(l10n, unanswered, hasForm: true)
        else
          ..._sending(l10n.timeLogButton, () => _submit(section)),
      ],
    );
  }
}
