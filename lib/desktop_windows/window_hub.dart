import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'window_prefs.dart';

enum WindowEdge {
  topLeft,
  top,
  topRight,
  left,
  right,
  bottomLeft,
  bottom,
  bottomRight,
}

enum WindowButton { minimize, maximize, close }

class ButtonLayout {
  const ButtonLayout(this.left, this.right);

  static const fallback = ButtonLayout([], [
    WindowButton.minimize,
    WindowButton.maximize,
    WindowButton.close,
  ]);

  final List<WindowButton> left;
  final List<WindowButton> right;

  bool get closeOnLeft => left.contains(WindowButton.close);

  static ButtonLayout parse(String raw) {
    if (!raw.contains(':')) return fallback;
    final sides = raw.split(':');
    List<WindowButton> side(String part) => [
      for (final name in part.split(',')) ?_byName[name.trim()],
    ];
    final left = side(sides[0]);
    final right = side(sides.sublist(1).join(','));
    if (left.isEmpty && right.isEmpty) return fallback;
    return ButtonLayout(left, right);
  }

  static const _byName = {
    'minimize': WindowButton.minimize,
    'maximize': WindowButton.maximize,
    'close': WindowButton.close,
  };
}

@immutable
class WindowState {
  const WindowState({
    this.maximized = false,
    this.fullscreen = false,
    this.tiled = false,
    this.focused = true,
  });

  final bool maximized;
  final bool fullscreen;
  final bool tiled;
  final bool focused;

  bool get square => maximized || fullscreen || tiled;
}

class WindowHub extends ChangeNotifier {
  WindowHub({
    required this.prefs,
    this.channel = const MethodChannel(channelName),
    this.readyTimeout = const Duration(seconds: 4),
    FlutterView? Function(int id)? findView,
  }) : _findView = findView ?? _platformView {
    channel.setMethodCallHandler(_onCall);
  }

  static const channelName = 'foryou/windows';
  static const playerDefaultSize = Size(360, 620);
  static const saveDelay = Duration(milliseconds: 400);

  static bool get supported => !kIsWeb && Platform.isLinux;

  final WindowPrefs prefs;
  final MethodChannel channel;
  final Duration readyTimeout;
  final FlutterView? Function(int id) _findView;

  bool customFrame = false;
  bool composited = false;
  bool x11 = false;
  bool waylandSession = false;
  bool onTopIgnored = false;
  ButtonLayout layout = ButtonLayout.fallback;
  int mainView = 0;
  final _states = <int, WindowState>{};

  int? _playerView;
  bool _detached = false;
  bool _busy = false;
  Timer? _saveSize;
  Timer? _savePosition;

  int? get playerView => _playerView;
  bool get detached => _detached;
  bool get onTop => prefs.playerOnTop;
  bool get onTopNeedsRestart =>
      onTop && waylandSession && !x11 && !onTopIgnored;
  bool get frameNeedsRestart => customFrame == prefs.systemFrame;

  WindowState stateOf(int view) => _states[view] ?? const WindowState();

  static FlutterView? _platformView(int id) =>
      PlatformDispatcher.instance.view(id: id);

  static Future<WindowHub?> start(WindowPrefs prefs) async {
    if (!supported) return null;
    final hub = WindowHub(prefs: prefs);
    try {
      await hub.setup();
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
    return hub;
  }

  Future<void> setup() async {
    final info = await channel.invokeMapMethod<String, Object?>('setup', {
      'customFrame': !prefs.systemFrame,
      'onTop': prefs.playerOnTop,
    });
    customFrame = !prefs.systemFrame;
    composited = info?['composited'] == true;
    x11 = info?['x11'] == true;
    waylandSession = info?['waylandSession'] == true;
    onTopIgnored = info?['onTopIgnored'] == true;
    layout = ButtonLayout.parse(info?['layout'] as String? ?? '');
    mainView = info?['mainView'] as int? ?? 0;
  }

  Future<void> restore() async {
    if (!prefs.playerDetached) return;
    await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
    await detach();
  }

  Future<void> detach() async {
    if (_busy || _playerView != null) return;
    _busy = true;
    try {
      final size = prefs.playerWindowSize ?? playerDefaultSize;
      final position = x11 ? prefs.playerWindowPosition : null;
      final id = await channel.invokeMethod<int>('openPlayer', {
        'width': size.width.round(),
        'height': size.height.round(),
        if (position != null) 'x': position.dx.round(),
        if (position != null) 'y': position.dy.round(),
        'onTop': prefs.playerOnTop,
      });
      if (id == null || !await _ready(id)) {
        await channel.invokeMethod<void>('closePlayer');
        return;
      }
      _playerView = id;
      _detached = true;
      notifyListeners();
      await prefs.setPlayerWindow(detached: true);
    } on PlatformException {
      return;
    } finally {
      _busy = false;
    }
  }

  Future<void> dock() async {
    if (_busy || _playerView == null) return;
    _busy = true;
    try {
      _playerView = null;
      _detached = false;
      notifyListeners();
      await _settled();
      await channel.invokeMethod<void>('closePlayer');
      await prefs.setPlayerWindow(detached: false);
    } finally {
      _busy = false;
    }
  }

  static Future<void> _settled() async {
    final binding = WidgetsBinding.instance;
    binding.scheduleFrame();
    await binding.endOfFrame;
  }

  Future<bool> _ready(int id) async {
    final until = DateTime.now().add(readyTimeout);
    while (_findView(id) == null) {
      if (DateTime.now().isAfter(until)) return false;
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    return true;
  }

  Future<void> setOnTop(bool on) async {
    await prefs.setPlayerWindow(onTop: on);
    notifyListeners();
    await _call('setOnTop', {'on': on});
  }

  void rememberPlayerSize(Size size) {
    if (size.isEmpty) return;
    _saveSize?.cancel();
    _saveSize = Timer(saveDelay, () => prefs.setPlayerWindow(size: size));
  }

  Future<void> startMove(int view) => _call('startMove', {'view': view});

  Future<void> startResize(int view, WindowEdge edge) =>
      _call('startResize', {'view': view, 'edge': edge.index});

  Future<void> windowMenu(int view) => _call('windowMenu', {'view': view});

  Future<void> minimize(int view) => _call('minimize', {'view': view});

  Future<void> toggleMaximize(int view) =>
      _call('toggleMaximize', {'view': view});

  Future<void> close(int view) => _call('close', {'view': view});

  Future<void> focusPlayer() => _call('focusPlayer', const {});

  Future<void> focusMain() => _call('focusMain', const {});

  Future<void> _call(String method, Map<String, Object?> args) async {
    try {
      await channel.invokeMethod<Object?>(method, args);
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  Future<Object?> _onCall(MethodCall call) async {
    final args = call.arguments;
    switch (call.method) {
      case 'state':
        if (args is! Map) return null;
        final view = args['view'];
        if (view is! int) return null;
        _states[view] = WindowState(
          maximized: args['maximized'] == true,
          fullscreen: args['fullscreen'] == true,
          tiled: args['tiled'] == true,
          focused: args['focused'] != false,
        );
        notifyListeners();
      case 'playerCloseRequested':
        await dock();
      case 'playerMoved':
        if (args is! Map) return null;
        final x = args['x'];
        final y = args['y'];
        if (x is! int || y is! int) return null;
        _savePosition?.cancel();
        _savePosition = Timer(
          saveDelay,
          () => prefs.setPlayerWindow(
            position: Offset(x.toDouble(), y.toDouble()),
          ),
        );
    }
    return null;
  }

  @override
  void dispose() {
    _saveSize?.cancel();
    _savePosition?.cancel();
    channel.setMethodCallHandler(null);
    super.dispose();
  }
}
