import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/desktop_windows/window_binding.dart';

void main() {
  final binding = WindowBinding();

  test('a minimized main window rests the app only without the player', () {
    void tell(AppLifecycleState state) =>
        binding.handleAppLifecycleStateChanged(state);

    tell(AppLifecycleState.resumed);
    tell(AppLifecycleState.inactive);
    tell(AppLifecycleState.hidden);
    expect(binding.lifecycleState, AppLifecycleState.hidden);
    tell(AppLifecycleState.inactive);
    tell(AppLifecycleState.resumed);

    binding.playerOpen = true;
    tell(AppLifecycleState.inactive);
    tell(AppLifecycleState.hidden);
    expect(binding.lifecycleState, AppLifecycleState.inactive);

    binding.playerOpen = false;
    expect(binding.lifecycleState, AppLifecycleState.hidden);

    binding.playerOpen = true;
    expect(binding.lifecycleState, AppLifecycleState.inactive);
    tell(AppLifecycleState.inactive);
    tell(AppLifecycleState.resumed);
    expect(binding.lifecycleState, AppLifecycleState.resumed);
  });
}
