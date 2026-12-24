import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../egg_entry.dart';
import '../egg_ticker.dart';

typedef SmokeWisp = ({Offset at, double radius, double alpha});

class EggSmoke {
  EggSmoke._();

  static const life = 11.0;
  static const stillTime = 4.0;

  static double unit(int k, int salt) {
    var h = (k * 73856093) ^ (salt * 19349663);
    h = (h ^ (h >> 13)) * 1274126177;
    h ^= h >> 16;
    return (h & 0xFFFF) / 0x10000;
  }

  static List<SmokeWisp> wispsAt(SmokePiece piece, double time) {
    final count = piece.count.clamp(0, 24);
    final span = life / math.max(0.1, piece.speed);
    return [
      for (var k = 0; k < count; k++)
        for (var lobe = 0; lobe < 2; lobe++) _wisp(piece, k, lobe, time, span),
    ];
  }

  static SmokeWisp _wisp(
    SmokePiece piece,
    int k,
    int lobe,
    double time,
    double span,
  ) {
    final phase = unit(k, 1);
    final t = ((time / span) + phase + lobe * 0.12) % 1.0;
    final x0 = 0.06 + unit(k, 2) * 0.88;
    final drift = (unit(k, 3) - 0.5) * 0.18;
    final curl = math.sin(time * 0.45 + k * 1.9 + lobe) * 0.05 * (0.4 + t);
    final y = 1.08 - t * (piece.height + 0.1);
    final radius = (0.07 + 0.2 * t) * (0.8 + unit(k, 4) * 0.5) * piece.size;
    final alpha =
        piece.opacity * math.sin(math.pi * t) * (lobe == 0 ? 1.0 : 0.7);
    return (
      at: Offset(x0 + drift * t + curl, y),
      radius: radius,
      alpha: alpha.clamp(0.0, 1.0),
    );
  }
}

class SmokeOverlay extends StatefulWidget {
  const SmokeOverlay({super.key, required this.piece, this.still = false});

  final SmokePiece piece;
  final bool still;

  @override
  State<SmokeOverlay> createState() => _SmokeOverlayState();
}

class _SmokeOverlayState extends EggAnimatedState<SmokeOverlay> {
  double time = 0;

  @override
  bool get still => widget.still;

  @override
  void advance(double seconds) => time += seconds;

  @override
  void didUpdateWidget(SmokeOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.still != widget.still) sync();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: SmokePainter(
        piece: widget.piece,
        time: () => widget.still ? EggSmoke.stillTime : time,
        repaint: frames,
      ),
    ),
  );
}

class SmokePainter extends CustomPainter {
  SmokePainter({
    required this.piece,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final SmokePiece piece;
  final double Function() time;
  final Paint _paint = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = math.min(size.width, size.height * 0.75);
    for (final w in EggSmoke.wispsAt(piece, time())) {
      if (w.alpha <= 0.004) continue;
      final center = Offset(w.at.dx * size.width, w.at.dy * size.height);
      final r = w.radius * unit;
      _paint.shader = RadialGradient(
        colors: [
          piece.color.withValues(alpha: w.alpha),
          piece.color.withValues(alpha: w.alpha * 0.45),
          piece.color.withValues(alpha: 0),
        ],
        stops: const [0, 0.5, 1],
      ).createShader(Rect.fromCircle(center: center, radius: r));
      canvas.drawCircle(center, r, _paint);
    }
    _paint.shader = null;
  }

  @override
  bool shouldRepaint(SmokePainter oldDelegate) => oldDelegate.piece != piece;
}
