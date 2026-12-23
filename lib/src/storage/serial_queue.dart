/// Runs tasks one after the other, in the order they were added. A failing
/// task reports to its own caller and does not stop the ones behind it.
class SerialQueue {
  Future<void> _tail = Future.value();

  Future<T> run<T>(Future<T> Function() task) {
    final result = _tail.then((_) => task());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}
