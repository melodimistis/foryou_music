import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

class FluidClock extends ChangeNotifier {
  FluidClock({this.seconds = 0});

  static const rest = Duration(milliseconds: 26);
  static const longestStep = 0.1;

  double seconds;
  double step = 0;
  bool _running = false;
  Duration? _last;
  Timer? _timer;
  int? _frame;

  bool get running => _running;

  bool get waiting => _timer != null || _frame != null;

  set running(bool value) {
    if (value == _running) return;
    _running = value;
    value ? painted() : _cancel();
  }

  void painted() {
    if (!_running || waiting) return;
    _timer = Timer(rest, () {
      _timer = null;
      _frame = SchedulerBinding.instance.scheduleFrameCallback(_tick);
    });
  }

  void _tick(Duration now) {
    _frame = null;
    final last = _last;
    _last = now;
    final passed = last == null ? 0.0 : (now - last).inMicroseconds / 1e6;
    step = passed.clamp(0.0, longestStep);
    seconds += step;
    notifyListeners();
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
    final frame = _frame;
    if (frame != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(frame);
    }
    _frame = null;
    _last = null;
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  static double phaseOf(int wave, double seconds) {
    final speed = _speeds[wave % _speeds.length];
    return (wave * 1.7 + speed * seconds) % (2 * pi);
  }

  static const _speeds = [
    0.171,
    -0.131,
    0.107,
    -0.193,
    -0.146,
    0.209,
    -0.092,
    0.161,
    0.125,
    -0.224,
    0.191,
    0.080,
  ];
}
