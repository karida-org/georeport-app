/// The server answered, but without what the answer must hold.
class UnusableAnswerError extends StateError {
  UnusableAnswerError(super.message);
}

/// The server does not know the user behind these credentials.
class CredentialsRefusedError extends StateError {
  CredentialsRefusedError()
    : super('These credentials were not accepted by the instance.');
}

/// Something needs the server while no connection is active.
class NotConnectedError extends StateError {
  NotConnectedError() : super('Not connected');
}
