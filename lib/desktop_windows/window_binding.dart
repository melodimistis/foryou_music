import 'package:flutter/widgets.dart';

class WindowBinding extends WidgetsFlutterBinding {
  AppLifecycleState? _told;
  bool _playerOpen = false;

  bool get playerOpen => _playerOpen;

  set playerOpen(bool open) {
    if (open == _playerOpen) return;
    _playerOpen = open;
    final told = _told;
    if (told != null) super.handleAppLifecycleStateChanged(shown(told, open));
  }

  static AppLifecycleState shown(AppLifecycleState state, bool playerOpen) =>
      playerOpen && state == AppLifecycleState.hidden
      ? AppLifecycleState.inactive
      : state;

  @override
  void handleAppLifecycleStateChanged(AppLifecycleState state) {
    _told = state;
    super.handleAppLifecycleStateChanged(shown(state, _playerOpen));
  }
}
