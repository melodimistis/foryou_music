import 'dart:math' as math;

import 'package:flutter/material.dart';

class FadedEdges extends StatelessWidget {
  const FadedEdges({
    super.key,
    required this.child,
    this.axis = Axis.horizontal,
    this.start = 0,
    this.end = 0,
  });

  final Widget child;
  final Axis axis;
  final double start;
  final double end;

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
            0,
            math.min(0.5, start / length),
            1 - math.min(0.5, end / length),
            1,
          ],
        ).createShader(rect);
      },
      child: child,
    );
  }
}
