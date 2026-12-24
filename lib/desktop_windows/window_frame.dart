import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import 'window_hub.dart';

class WindowFrame extends StatelessWidget {
  const WindowFrame({
    super.key,
    required this.view,
    required this.child,
    this.titleBar = false,
  });

  static const radius = 12.0;
  static const barHeight = 32.0;
  static const edge = 6.0;
  static const corner = 14.0;
  static const borderColor = Color(0x24FFFFFF);

  final int view;
  final Widget child;
  final bool titleBar;

  static double radiusOf(WindowHub hub, int view) =>
      hub.composited && !hub.stateOf(view).square ? radius : 0;

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<WindowHub?>();
    if (hub == null || !hub.customFrame) return child;
    final state = hub.stateOf(view);
    final round = radiusOf(hub, view);
    Widget body = child;
    if (titleBar) {
      final mq = MediaQuery.of(context);
      body = Stack(
        children: [
          MediaQuery(
            data: mq.copyWith(
              padding: mq.padding.copyWith(top: mq.padding.top + barHeight),
              viewPadding: mq.viewPadding.copyWith(
                top: mq.viewPadding.top + barHeight,
              ),
            ),
            child: child,
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: barHeight,
            child: WindowTitleBar(view: view),
          ),
        ],
      );
    }
    if (!state.square) {
      body = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: borderColor),
          borderRadius: BorderRadius.circular(round),
        ),
        child: body,
      );
    }
    if (round > 0) {
      body = ClipRRect(borderRadius: BorderRadius.circular(round), child: body);
    }
    if (state.square) return body;
    return ResizeEdges(view: view, child: body);
  }
}

class WindowTitleBar extends StatelessWidget {
  const WindowTitleBar({super.key, required this.view});

  final int view;

  @override
  Widget build(BuildContext context) {
    final layout = context.select<WindowHub, ButtonLayout>((h) => h.layout);
    return Row(
      children: [
        if (layout.left.isNotEmpty)
          WindowButtons(view: view, buttons: layout.left),
        Expanded(child: WindowDragArea(view: view, onDoubleTap: true)),
        if (layout.right.isNotEmpty)
          WindowButtons(view: view, buttons: layout.right),
      ],
    );
  }
}

class WindowDragArea extends StatelessWidget {
  const WindowDragArea({
    super.key,
    required this.view,
    this.onDoubleTap = false,
    this.systemMenu = true,
    this.child,
  });

  final int view;
  final bool onDoubleTap;
  final bool systemMenu;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final hub = context.read<WindowHub?>();
    if (hub == null) return child ?? const SizedBox.expand();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) => hub.startMove(view),
      onDoubleTap: onDoubleTap ? () => hub.toggleMaximize(view) : null,
      onSecondaryTapUp: systemMenu ? (_) => hub.windowMenu(view) : null,
      child: child ?? const SizedBox.expand(),
    );
  }
}

class WindowButtons extends StatefulWidget {
  const WindowButtons({
    super.key,
    required this.view,
    required this.buttons,
    this.onClose,
  });

  static const size = 12.0;
  static const gap = 8.0;
  static const inset = 12.0;

  final int view;
  final List<WindowButton> buttons;
  final VoidCallback? onClose;

  @override
  State<WindowButtons> createState() => _WindowButtonsState();
}

class _WindowButtonsState extends State<WindowButtons> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final hub = context.read<WindowHub>();
    final state = context.select<WindowHub, WindowState>(
      (h) => h.stateOf(widget.view),
    );
    final l = context.l;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: WindowButtons.inset),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, b) in widget.buttons.indexed) ...[
              if (i > 0) const SizedBox(width: WindowButtons.gap),
              switch (b) {
                WindowButton.minimize => WindowCircle(
                  label: l.windowMinimize,
                  icon: Icons.remove_rounded,
                  hover: _hover,
                  focused: state.focused,
                  onTap: () => hub.minimize(widget.view),
                ),
                WindowButton.maximize => WindowCircle(
                  label: state.maximized ? l.restore : l.maximize,
                  icon: state.maximized
                      ? Icons.close_fullscreen_rounded
                      : Icons.open_in_full_rounded,
                  hover: _hover,
                  focused: state.focused,
                  onTap: () => hub.toggleMaximize(widget.view),
                ),
                WindowButton.close => WindowCircle(
                  label: l.windowClose,
                  icon: Icons.close_rounded,
                  hover: _hover,
                  focused: state.focused,
                  onTap: widget.onClose ?? () => hub.close(widget.view),
                ),
              },
            ],
          ],
        ),
      ),
    );
  }
}

class WindowCircle extends StatefulWidget {
  const WindowCircle({
    super.key,
    required this.label,
    required this.icon,
    required this.hover,
    required this.focused,
    required this.onTap,
  });

  static const idle = Color(0x47FFFFFF);
  static const blurred = Color(0x1FFFFFFF);
  static const lit = Color(0xD9FFFFFF);
  static const pressed = Color(0xFFFFFFFF);
  static const glyph = Color(0xCC000000);

  final String label;
  final IconData icon;
  final bool hover;
  final bool focused;
  final VoidCallback onTap;

  @override
  State<WindowCircle> createState() => _WindowCircleState();
}

class _WindowCircleState extends State<WindowCircle> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final color = _down
        ? WindowCircle.pressed
        : widget.hover
        ? WindowCircle.lit
        : widget.focused
        ? WindowCircle.idle
        : WindowCircle.blurred;
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTap: () {
          setState(() => _down = false);
          widget.onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: WindowButtons.size,
            height: WindowButtons.size,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 120),
              opacity: widget.hover ? 1 : 0,
              child: Icon(widget.icon, size: 9, color: WindowCircle.glyph),
            ),
          ),
        ),
      ),
    );
  }
}

class ResizeEdges extends StatelessWidget {
  const ResizeEdges({super.key, required this.view, required this.child});

  final int view;
  final Widget child;

  static MouseCursor cursorFor(WindowEdge edge) => switch (edge) {
    WindowEdge.topLeft => SystemMouseCursors.resizeUpLeft,
    WindowEdge.top => SystemMouseCursors.resizeUp,
    WindowEdge.topRight => SystemMouseCursors.resizeUpRight,
    WindowEdge.left => SystemMouseCursors.resizeLeft,
    WindowEdge.right => SystemMouseCursors.resizeRight,
    WindowEdge.bottomLeft => SystemMouseCursors.resizeDownLeft,
    WindowEdge.bottom => SystemMouseCursors.resizeDown,
    WindowEdge.bottomRight => SystemMouseCursors.resizeDownRight,
  };

  @override
  Widget build(BuildContext context) {
    final hub = context.read<WindowHub>();
    const e = WindowFrame.edge;
    const c = WindowFrame.corner;
    Widget zone(WindowEdge edge) => MouseRegion(
      cursor: cursorFor(edge),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (event.buttons == 1) hub.startResize(view, edge);
        },
      ),
    );
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          left: c,
          right: c,
          top: 0,
          height: e,
          child: zone(WindowEdge.top),
        ),
        Positioned(
          left: c,
          right: c,
          bottom: 0,
          height: e,
          child: zone(WindowEdge.bottom),
        ),
        Positioned(
          top: c,
          bottom: c,
          left: 0,
          width: e,
          child: zone(WindowEdge.left),
        ),
        Positioned(
          top: c,
          bottom: c,
          right: 0,
          width: e,
          child: zone(WindowEdge.right),
        ),
        Positioned(
          left: 0,
          top: 0,
          width: c,
          height: e,
          child: zone(WindowEdge.topLeft),
        ),
        Positioned(
          left: 0,
          top: 0,
          width: e,
          height: c,
          child: zone(WindowEdge.topLeft),
        ),
        Positioned(
          right: 0,
          top: 0,
          width: c,
          height: e,
          child: zone(WindowEdge.topRight),
        ),
        Positioned(
          right: 0,
          top: 0,
          width: e,
          height: c,
          child: zone(WindowEdge.topRight),
        ),
        Positioned(
          left: 0,
          bottom: 0,
          width: c,
          height: e,
          child: zone(WindowEdge.bottomLeft),
        ),
        Positioned(
          left: 0,
          bottom: 0,
          width: e,
          height: c,
          child: zone(WindowEdge.bottomLeft),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          width: c,
          height: e,
          child: zone(WindowEdge.bottomRight),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          width: e,
          height: c,
          child: zone(WindowEdge.bottomRight),
        ),
      ],
    );
  }
}
