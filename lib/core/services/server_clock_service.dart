// Monotonic estimate while this process is alive; not an offline trust anchor.
class ServerClockService {
  DateTime? _anchor;
  final Stopwatch _elapsed = Stopwatch();
  void synchronize(DateTime serverTime) {
    _anchor = serverTime.toUtc();
    _elapsed
      ..reset()
      ..start();
  }

  DateTime? get now => _anchor?.add(_elapsed.elapsed);
}
