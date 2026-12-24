import 'package:flutter/widgets.dart';

class DesktopShell extends InheritedWidget {
  const DesktopShell({
    super.key,
    required this.navigator,
    required super.child,
  });

  final GlobalKey<NavigatorState> navigator;

  static DesktopShell? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DesktopShell>();

  @override
  bool updateShouldNotify(DesktopShell old) => old.navigator != navigator;
}
