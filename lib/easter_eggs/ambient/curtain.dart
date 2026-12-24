import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../providers/player_controller.dart';
import '../egg_entry.dart';
import '../egg_ticker.dart';
import 'pulse.dart';

class EggCurtain {
  EggCurtain._();

  static const rise = 0.9;
  static const fall = 1.2;

  static double _smooth(double x) {
    final t = x.clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  static double peekAt(CurtainPiece piece, Duration at) {
    final t = at.inMicroseconds / Duration.microsecondsPerSecond;
    var level = 0.0;
    for (final (from, length) in piece.peeks) {
      final start = from.inMicroseconds / Duration.microsecondsPerSecond;
      final span = length.inMicroseconds / Duration.microsecondsPerSecond;
      final dt = t - start;
      if (dt < 0 || dt > span) continue;
      final v = math.min(_smooth(dt / rise), _smooth((span - dt) / fall));
      level = math.max(level, v * piece.peek);
    }
    return level;
  }

  static double closeAt(CurtainPiece piece, Duration at) {
    final close = piece.close;
    if (close == null || at < close) return 0;
    final span = piece.closeLength.inMicroseconds;
    if (span <= 0) return 1;
    final x = (at - close).inMicroseconds / span;
    return Curves.easeInOutCubic.transform(x.clamp(0.0, 1.0));
  }

  static double levelAt(CurtainPiece piece, Duration at) =>
      math.max(peekAt(piece, at), closeAt(piece, at));
}

class CurtainOverlay extends StatefulWidget {
  const CurtainOverlay({super.key, required this.piece, this.still = false});

  final CurtainPiece piece;
  final bool still;

  @override
  State<CurtainOverlay> createState() => _CurtainOverlayState();
}

class _CurtainOverlayState extends EggAnimatedState<CurtainOverlay>
    with EggSongTime<CurtainOverlay> {
  @override
  bool get still => widget.still;

  @override
  void advance(double seconds) => tickSong(seconds);

  @override
  void didUpdateWidget(CurtainOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.still != widget.still) sync();
  }

  @override
  Widget build(BuildContext context) {
    final at = widget.still
        ? context.select<PlayerController?, Duration>(
            (p) => p?.position ?? Duration.zero,
          )
        : null;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: CurtainPainter(
          piece: widget.piece,
          position: () => at ?? song,
          repaint: frames,
        ),
      ),
    );
  }
}

class CurtainPainter extends CustomPainter {
  CurtainPainter({
    required this.piece,
    required this.position,
    required Listenable repaint,
  }) : super(repaint: repaint);

  static const valanceShare = 0.085;
  static const swags = 4;

  final CurtainPiece piece;
  final Duration Function() position;
  final Paint _paint = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final at = position();
    final level = EggCurtain.levelAt(piece, at);
    final valance = EggCurtain.closeAt(piece, at);
    if (level <= 0 && valance <= 0) return;
    final reach = size.width * 0.5 * level + (level >= 1 ? 2 : 0);
    if (reach > 0) {
      _panel(canvas, size, reach, left: true);
      _panel(canvas, size, reach, left: false);
    }
    if (valance > 0) _valance(canvas, size, valance);
  }

  void _panel(Canvas canvas, Size size, double reach, {required bool left}) {
    final h = size.height;
    final sway = reach * 0.08;
    final inner = left ? reach : size.width - reach;
    final outer = left ? -2.0 : size.width + 2;
    final path = Path()
      ..moveTo(outer, 0)
      ..lineTo(inner, 0)
      ..quadraticBezierTo(
        inner + (left ? -sway : sway),
        h * 0.55,
        inner + (left ? sway * 0.4 : -sway * 0.4),
        h,
      )
      ..lineTo(outer, h)
      ..close();
    final folds = math.max(3, (reach / 26).round());
    final fold = reach / folds;
    final x0 = left ? 0.0 : size.width - reach;
    _paint
      ..style = PaintingStyle.fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        Offset(x0, 0),
        Offset(x0 + fold, 0),
        [piece.shade, piece.color, piece.color, piece.shade],
        const [0, 0.35, 0.6, 1],
        TileMode.repeated,
      );
    canvas.drawPath(path, _paint);
    _paint.shader = ui.Gradient.linear(
      Offset(inner, 0),
      Offset(left ? inner - fold * 1.6 : inner + fold * 1.6, 0),
      [piece.shade.withValues(alpha: 0.55), piece.shade.withValues(alpha: 0)],
    );
    canvas.drawPath(path, _paint);
    _paint.shader = ui.Gradient.linear(Offset(0, h * 0.7), Offset(0, h), [
      piece.shade.withValues(alpha: 0),
      piece.shade.withValues(alpha: 0.5),
    ]);
    canvas.drawPath(path, _paint);
    _paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = piece.trim.withValues(alpha: 0.8);
    final edge = Path()
      ..moveTo(inner, 0)
      ..quadraticBezierTo(
        inner + (left ? -sway : sway),
        h * 0.55,
        inner + (left ? sway * 0.4 : -sway * 0.4),
        h,
      );
    canvas.drawPath(edge, _paint);
    _paint.style = PaintingStyle.fill;
  }

  void _valance(Canvas canvas, Size size, double level) {
    final depth = size.height * valanceShare;
    final top = -depth * (1 - level);
    final w = size.width / swags;
    final path = Path()..moveTo(-2, top);
    path.lineTo(size.width + 2, top);
    path.lineTo(size.width + 2, top + depth * 0.55);
    for (var i = swags - 1; i >= 0; i--) {
      final x1 = w * i;
      path.quadraticBezierTo(
        x1 + w / 2,
        top + depth * 1.25,
        x1,
        top + depth * 0.55,
      );
    }
    path.close();
    _paint
      ..style = PaintingStyle.fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(Offset(0, top), Offset(0, top + depth), [
        piece.shade,
        piece.color,
      ]);
    canvas.drawPath(path, _paint);
    _paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = piece.trim;
    final hem = Path()..moveTo(-2, top + depth * 0.55);
    for (var i = 0; i < swags; i++) {
      final x0 = w * i;
      hem
        ..moveTo(x0, top + depth * 0.55)
        ..quadraticBezierTo(
          x0 + w / 2,
          top + depth * 1.25,
          x0 + w,
          top + depth * 0.55,
        );
    }
    canvas.drawPath(hem, _paint);
    _paint.style = PaintingStyle.fill;
  }

  @override
  bool shouldRepaint(CurtainPainter oldDelegate) => oldDelegate.piece != piece;
}
