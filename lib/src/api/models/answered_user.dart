/// Whose view an answer of the change feed or a bundle shows.
class AnsweredUser {
  const AnsweredUser({required this.id, required this.loggedIn});

  /// Null when the answer does not say, as on older servers.
  static AnsweredUser? tryParse(Object? json) => switch (json) {
    {'id': final num id, 'logged_in': final bool loggedIn} => AnsweredUser(
      id: id.toInt(),
      loggedIn: loggedIn,
    ),
    _ => null,
  };

  final int id;

  /// False for an anonymous visitor: the credentials did not arrive.
  final bool loggedIn;
}

/// The server answered with what another account may see. Taking that answer
/// over would remove everything the other account has no access to.
class OtherAccountException implements Exception {
  const OtherAccountException();

  @override
  String toString() => 'The server answered for a different account.';
}
