/// Decides when the change feed alone cannot bring the list up to date.
///
/// The feed reports issues that changed. An issue the user has just been
/// given access to has not changed, so it never appears there, although the
/// server names it among the visible ones. Such an id is only given up on
/// after a while: the feed holds back the latest changes for some seconds,
/// so a new issue is missing for a moment as a matter of course.
class MissingIssues {
  static const patience = Duration(seconds: 30);

  final _since = <int, DateTime>{};

  /// Ids that a full reload did not bring either; asking again is pointless.
  final _unavailable = <int>{};

  /// Whether to load everything again, given the ids the server says are
  /// [visible] and the ones [held] after reading the feed to its end.
  bool needReload({
    required Set<int> visible,
    required Iterable<int> held,
    required DateTime now,
  }) {
    final missing = visible.difference(held.toSet())..removeAll(_unavailable);
    _since.removeWhere((id, _) => !missing.contains(id));
    for (final id in missing) {
      _since.putIfAbsent(id, () => now);
    }
    return _since.values.any((since) => now.difference(since) >= patience);
  }

  void reloaded({required Iterable<int> held}) {
    _unavailable.addAll(_since.keys.toSet().difference(held.toSet()));
    _since.clear();
  }
}
