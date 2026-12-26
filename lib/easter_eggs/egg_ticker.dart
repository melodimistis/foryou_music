import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

abstract class EggAnimatedState<T extends StatefulWidget> extends State<T>
    with SingleTickerProviderStateMixin<T>, WidgetsBindingObserver {
  static const maxStep = 0.05;

  late final Ticker _ticker = createTicker(_tick);
  final frames = ValueNotifier<int>(0);
  Duration _last = Duration.zero;
  bool _foreground = true;

  bool get still;

  bool get done => false;

  bool get running => _ticker.isActive;

  void advance(double seconds);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || _visible(state);
    sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = _visible(state);
    sync();
  }

  static bool _visible(AppLifecycleState state) => switch (state) {
    AppLifecycleState.resumed => true,
    AppLifecycleState.inactive => switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.windows ||
      TargetPlatform.macOS => true,
      _ => false,
    },
    _ => false,
  };

  void sync() {
    final run = _foreground && !still && !done;
    if (run && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    final dt =
        (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = elapsed;
    advance(dt.clamp(0.0, maxStep));
    frames.value++;
    if (done) _ticker.stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    frames.dispose();
    super.dispose();
  }
}
