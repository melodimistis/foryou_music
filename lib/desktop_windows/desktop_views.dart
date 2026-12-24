import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'player_window.dart';
import 'window_hub.dart';

class DesktopViews extends StatelessWidget {
  const DesktopViews({super.key, required this.main});

  final Widget main;

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<WindowHub>();
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    final id = hub.playerView;
    final player = id == null ? null : dispatcher.view(id: id);
    return ViewCollection(
      views: [
        View(
          key: const ValueKey('main'),
          view: dispatcher.implicitView!,
          child: main,
        ),
        if (player != null)
          View(
            key: const ValueKey('player'),
            view: player,
            child: PlayerWindowApp(view: player.viewId),
          ),
      ],
    );
  }
}
