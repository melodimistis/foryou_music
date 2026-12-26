import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/scroll_behavior.dart';
import 'tips.dart';

class FadedEdges extends StatelessWidget {
  const FadedEdges({
    super.key,
    required this.child,
    this.axis = Axis.horizontal,
    this.start = 0,
    this.end = 0,
    this.under = 0,
  });

  final Widget child;
  final Axis axis;
  final double start;
  final double end;
  final double under;

  @override
  Widget build(BuildContext context) {
    final across = axis == Axis.horizontal;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) {
        final length = math.max(1.0, across ? rect.width : rect.height);
        return LinearGradient(
          begin: across ? Alignment.centerLeft : Alignment.topCenter,
          end: across ? Alignment.centerRight : Alignment.bottomCenter,
          colors: const [
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          stops: [
            math.min(0.5, under / length),
            math.min(0.5, (under + start) / length),
            1 - math.min(0.5, end / length),
            1,
          ],
        ).createShader(rect);
      },
      child: child,
    );
  }
}

class ScrollFade extends StatefulWidget {
  const ScrollFade({
    super.key,
    required this.child,
    this.axis = Axis.vertical,
    this.reach = 40,
    this.under = 0,
  });

  final Widget child;
  final Axis axis;
  final double reach;
  final double under;

  @override
  State<ScrollFade> createState() => _ScrollFadeState();
}

class _ScrollFadeState extends State<ScrollFade> {
  final _hidden = ValueNotifier<(double, double)>((0, 0));

  @override
  void dispose() {
    _hidden.dispose();
    super.dispose();
  }

  bool _onScroll(Notification notification) {
    final metrics = switch (notification) {
      ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
      ScrollUpdateNotification(depth: 0, :final metrics) => metrics,
      _ => null,
    };
    if (metrics != null && metrics.axis == widget.axis) {
      _hidden.value = (
        math.min(widget.reach, metrics.extentBefore),
        math.min(widget.reach, metrics.extentAfter),
      );
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (Tip.onTouch) return widget.child;
    return NotificationListener<Notification>(
      onNotification: _onScroll,
      child: ValueListenableBuilder(
        valueListenable: _hidden,
        builder: (context, hidden, child) => FadedEdges(
          axis: widget.axis,
          start: hidden.$1,
          end: hidden.$2,
          under: widget.under,
          child: child!,
        ),
        child: Material(
          type: MaterialType.transparency,
          clipBehavior: widget.axis == Axis.vertical
              ? Clip.hardEdge
              : Clip.none,
          child: widget.child,
        ),
      ),
    );
  }
}

class ShelfScroll extends StatelessWidget {
  const ShelfScroll({super.key, required this.child, this.above = 0});

  final Widget child;
  final double above;

  @override
  Widget build(BuildContext context) {
    final shelf = DragScroll(child: child);
    if (above <= 0) return ScrollFade(axis: Axis.horizontal, child: shelf);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          top: -above,
          child: ScrollFade(
            axis: Axis.horizontal,
            child: ClipRect(
              child: Padding(
                padding: EdgeInsets.only(top: above),
                child: shelf,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
