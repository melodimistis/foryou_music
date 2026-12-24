import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../providers/player_controller.dart';
import '../egg_entry.dart';
import '../egg_ticker.dart';
import 'pulse.dart';

class EggCamcorder {
  EggCamcorder._();

  static const bracket = 22.0;
  static const side = 14.0;
  static const top = 6.0;
  static const blink = Duration(milliseconds: 1000);
  static const blinkOn = Duration(milliseconds: 620);

  static bool dotOn(Duration at, {bool still = false}) =>
      still ||
      at.inMilliseconds % blink.inMilliseconds < blinkOn.inMilliseconds;

  static String timecode(Duration at) {
    final s = at.inSeconds;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(s ~/ 3600)}:${two(s ~/ 60 % 60)}:${two(s % 60)}';
  }
}

class CamcorderOverlay extends StatefulWidget {
  const CamcorderOverlay({super.key, required this.piece, this.still = false});

  final CamcorderPiece piece;
  final bool still;

  @override
  State<CamcorderOverlay> createState() => _CamcorderOverlayState();
}

class _CamcorderOverlayState extends EggAnimatedState<CamcorderOverlay>
    with EggSongTime<CamcorderOverlay> {
  @override
  bool get still => widget.still;

  @override
  void advance(double seconds) => tickSong(seconds);

  @override
  void didUpdateWidget(CamcorderOverlay oldWidget) {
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
    final pad = MediaQuery.paddingOf(context);
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: CamcorderPainter(
          piece: widget.piece,
          padding: pad,
          still: widget.still,
          position: () => at ?? song,
          repaint: frames,
        ),
      ),
    );
  }
}

class CamcorderPainter extends CustomPainter {
  CamcorderPainter({
    required this.piece,
    required this.padding,
    required this.position,
    required Listenable repaint,
    this.still = false,
  }) : super(repaint: repaint);

  final CamcorderPiece piece;
  final EdgeInsets padding;
  final Duration Function() position;
  final bool still;
  final Paint _paint = Paint()..isAntiAlias = true;
  TextPainter? _label;
  TextPainter? _date;
  TextPainter? _code;
  int _codeSecond = -1;

  Rect viewOf(Size size) => Rect.fromLTRB(
    EggCamcorder.side,
    padding.top + EggCamcorder.top,
    size.width - EggCamcorder.side,
    size.height - padding.bottom - EggCamcorder.side,
  );

  TextPainter _text(String text, double size, Color color) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Galmuri',
        fontSize: size,
        height: 1,
        color: color,
        letterSpacing: 1.2,
        shadows: const [Shadow(color: Color(0x99000000), blurRadius: 3)],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final at = position();
    final ink = piece.color.withValues(alpha: piece.opacity);
    final view = viewOf(size);
    if (view.width <= 0 || view.height <= 0) return;
    const b = EggCamcorder.bracket;
    _paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.square
      ..color = ink;
    final corners = Path()
      ..moveTo(view.left, view.top + b)
      ..lineTo(view.left, view.top)
      ..lineTo(view.left + b, view.top)
      ..moveTo(view.right - b, view.top)
      ..lineTo(view.right, view.top)
      ..lineTo(view.right, view.top + b)
      ..moveTo(view.left, view.bottom - b)
      ..lineTo(view.left, view.bottom)
      ..lineTo(view.left + b, view.bottom)
      ..moveTo(view.right - b, view.bottom)
      ..lineTo(view.right, view.bottom)
      ..lineTo(view.right, view.bottom - b);
    canvas.drawPath(corners, _paint);
    final base = view.bottom - 10;
    final label = _label ??= _text(piece.label, 12, ink);
    final labelTop = base - label.height - (piece.date.isEmpty ? 0 : 16);
    if (EggCamcorder.dotOn(at, still: still)) {
      _paint
        ..style = PaintingStyle.fill
        ..color = piece.dot.withValues(alpha: piece.opacity);
      canvas.drawCircle(
        Offset(view.left + 14, labelTop + label.height / 2),
        4.5,
        _paint,
      );
    }
    label.paint(canvas, Offset(view.left + 24, labelTop));
    if (piece.date.isNotEmpty) {
      final date = _date ??= _text(piece.date, 10, ink);
      date.paint(canvas, Offset(view.left + 10, base - date.height));
    }
    if (_code == null || _codeSecond != at.inSeconds) {
      _codeSecond = at.inSeconds;
      _code = _text(EggCamcorder.timecode(at), 12, ink);
    }
    final code = _code!;
    code.paint(
      canvas,
      Offset(view.right - 10 - code.width, base - code.height),
    );
  }

  @override
  bool shouldRepaint(CamcorderPainter oldDelegate) =>
      oldDelegate.piece != piece || oldDelegate.padding != padding;
}
