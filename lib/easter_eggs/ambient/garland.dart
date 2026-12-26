import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../egg_entry.dart';
import '../egg_ticker.dart';
import 'pulse.dart';

class EggGarland {
  EggGarland._();

  static const top = 0.1;
  static const bottom = 0.74;
  static const spacing = 46.0;
  static const lighting = 1.5;
  static const fade = 1.2;

  static double levelAt(GarlandPiece piece, Duration song) {
    if (song < piece.from || song >= piece.until) return 0;
    final left = (piece.until - song).inMicroseconds / 1e6;
    return math.min(1, left / fade);
  }

  static double bulbAt(
    GarlandPiece piece,
    Duration song,
    int index,
    int count,
  ) {
    final since = (song - piece.from).inMicroseconds / 1e6;
    final own = since - lighting * index / math.max(1, count);
    if (own <= 0) return 0;
    final beat = (since * piece.bpm / 60).floor();
    final bright = (beat + index).isEven ? 1.0 : 0.45;
    return math.min(1, own / 0.15) * bright * levelAt(piece, song);
  }

  static Offset pointAt(Size size, double y, {required bool right}) {
    final x = 7 + 4 * math.sin(y / 34);
    return Offset(right ? size.width - x : x, y);
  }
}

class GarlandOverlay extends StatefulWidget {
  const GarlandOverlay({super.key, required this.piece, this.still = false});

  final GarlandPiece piece;
  final bool still;

  @override
  State<GarlandOverlay> createState() => _GarlandOverlayState();
}

class _GarlandOverlayState extends EggAnimatedState<GarlandOverlay>
    with EggSongTime<GarlandOverlay> {
  @override
  bool get still => widget.still;

  @override
  void advance(double seconds) => tickSong(seconds);

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: GarlandPainter(
        piece: widget.piece,
        song: () => song,
        repaint: frames,
      ),
    ),
  );
}

class GarlandPainter extends CustomPainter {
  GarlandPainter({required this.piece, required this.song, super.repaint});

  final GarlandPiece piece;
  final Duration Function() song;

  @override
  void paint(Canvas canvas, Size size) {
    final now = song();
    final level = EggGarland.levelAt(piece, now);
    if (level <= 0 || size.isEmpty) return;
    final from = size.height * EggGarland.top;
    final to = size.height * EggGarland.bottom;
    final count = ((to - from) / EggGarland.spacing).floor();
    final wire = Paint()
      ..color = piece.wire.withValues(alpha: piece.wire.a * level)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (final right in const [false, true]) {
      final path = Path();
      for (var y = from; y <= to; y += 6) {
        final p = EggGarland.pointAt(size, y, right: right);
        y == from ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, wire);
      for (var i = 0; i < count; i++) {
        final lit = EggGarland.bulbAt(piece, now, i, count);
        final at = EggGarland.pointAt(
          size,
          from + (i + 0.5) * EggGarland.spacing,
          right: right,
        );
        final color = piece.colors[(i + (right ? 1 : 0)) % piece.colors.length];
        canvas
          ..drawCircle(
            at,
            13,
            Paint()..color = color.withValues(alpha: 0.16 * lit),
          )
          ..drawCircle(
            at,
            7.5,
            Paint()..color = color.withValues(alpha: 0.3 * lit),
          )
          ..drawCircle(
            at,
            3.8,
            Paint()..color = color.withValues(alpha: 0.35 * level + 0.65 * lit),
          );
      }
    }
  }

  @override
  bool shouldRepaint(GarlandPainter oldDelegate) => oldDelegate.piece != piece;
}
