import 'dart:collection';
import 'dart:math' as math;

abstract final class Local {
  static final _watch = Stopwatch()..start();

  static int get now => _watch.elapsedMicroseconds;
}

class _Sample {
  const _Sample(this.at, this.least, this.most);

  final int at;
  final int least;
  final int most;
}

class RoomClock {
  RoomClock({this.leads = false, int Function()? local})
    : _local = local ?? (() => Local.now);

  static const _window = 60 * 1000 * 1000;
  static const _longest = 1500 * 1000;
  static const _kept = 600;
  static const _enough = 6;
  static const _drift = 0.00006;

  final bool leads;
  final int Function() _local;
  final _samples = ListQueue<_Sample>();
  int _offset = 0;
  int _doubt = 0;

  bool get ready => leads || _samples.length >= _enough;

  int get offset => leads ? 0 : _offset;

  int get doubt => _doubt;

  int get now => _local() + offset;

  int toRoom(int local) => local + offset;

  void add({required int sent, required int remote, required int received}) {
    final trip = received - sent;
    if (leads || trip < 0 || trip > _longest) return;
    _samples.addLast(_Sample(received, remote - received, remote - sent));
    while (_samples.length > _kept || received - _samples.first.at > _window) {
      _samples.removeFirst();
    }
    var least = double.negativeInfinity;
    var most = double.infinity;
    for (final s in _samples) {
      final slack = (received - s.at) * _drift;
      least = math.max(least, s.least - slack);
      most = math.min(most, s.most + slack);
    }
    if (most < least) {
      final last = _samples.last;
      _samples
        ..clear()
        ..add(last);
      least = last.least.toDouble();
      most = last.most.toDouble();
    }
    _offset = ((least + most) / 2).round();
    _doubt = (most - least).round();
  }
}
