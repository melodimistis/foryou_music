import 'dart:math';

import 'package:flutter/material.dart';

import 'cover_palette.dart';

class CoverGradient extends StatefulWidget {
  const CoverGradient({super.key, required this.palette, this.child});

  final CoverPalette palette;
  final Widget? child;

  static const loop = Duration(seconds: 24);

  @override
  State<CoverGradient> createState() => _CoverGradientState();
}

class _CoverGradientState extends State<CoverGradient>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: CoverGradient.loop,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: CoverGradientPainter(palette: widget.palette, phase: _clock),
        child: widget.child,
      ),
    );
  }
}

class CoverGradientPainter extends CustomPainter {
  CoverGradientPainter({required this.palette, required this.phase})
    : super(repaint: phase);

  final CoverPalette palette;
  final Animation<double> phase;

  static Offset blobAt(int i, double t) {
    final a = 2 * pi * t + i * 2.1;
    return Offset(
      0.5 + 0.38 * cos(a + i),
      0.5 + 0.34 * sin(a * (i.isEven ? 1 : -1)),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final colors = palette.colors;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors[1], colors[0]],
        ).createShader(rect),
    );
    final reach = size.longestSide * 0.75;
    for (var i = 0; i < colors.length; i++) {
      final p = blobAt(i, phase.value);
      final center = Offset(p.dx * size.width, p.dy * size.height);
      final c = colors[(i + 2) % colors.length];
      canvas.drawCircle(
        center,
        reach,
        Paint()
          ..shader = RadialGradient(
            colors: [c.withValues(alpha: 0.85), c.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: center, radius: reach)),
      );
    }
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            const Color(0xFF000000).withValues(alpha: 0.45),
            const Color(0xFF000000).withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(CoverGradientPainter old) => old.palette != palette;
}
