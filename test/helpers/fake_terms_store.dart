import 'package:georeport/src/terms/terms_acceptance.dart';

/// Keeps the accepted version in memory; [broken] fails like bad storage.
class FakeTermsStore implements TermsStore {
  FakeTermsStore({bool accepted = false, this.broken = false})
    : version = accepted ? currentTermsVersion : 0;

  int version;
  final bool broken;

  @override
  Future<int> acceptedVersion() async =>
      broken ? throw Exception('unreadable') : version;

  @override
  Future<void> accept(int accepted) async {
    if (broken) {
      throw Exception('not writable');
    }
    version = accepted;
  }
}
