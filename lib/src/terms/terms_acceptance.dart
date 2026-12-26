import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Raise this when the terms change in a way people have to accept again.
const currentTermsVersion = 1;

/// Remembers on this device which version of the terms was accepted.
class TermsStore {
  TermsStore([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  static const _key = 'terms.accepted_version';

  final SharedPreferencesAsync _prefs;

  Future<int> acceptedVersion() async => await _prefs.getInt(_key) ?? 0;

  Future<void> accept(int version) => _prefs.setInt(_key, version);
}

final termsStoreProvider = Provider<TermsStore>((ref) => TermsStore());

/// Whether the current terms are accepted.
final termsAcceptedProvider = AsyncNotifierProvider<TermsAcceptance, bool>(
  TermsAcceptance.new,
);

class TermsAcceptance extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    try {
      final accepted = await ref.watch(termsStoreProvider).acceptedVersion();
      return accepted >= currentTermsVersion;
    } on Exception {
      // Unreadable storage must not skip the terms, so they are shown again.
      return false;
    }
  }

  Future<void> accept() async {
    state = const AsyncData(true);
    try {
      await ref.read(termsStoreProvider).accept(currentTermsVersion);
    } on Exception {
      // Accepted for now; the next start asks again.
    }
  }
}
