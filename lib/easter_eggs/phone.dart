import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../providers/player_controller.dart';
import 'ambient/pulse.dart';
import 'easter_egg_controller.dart';
import 'egg_entry.dart';
import 'egg_ticker.dart';

enum PhoneStage { hidden, ringing, talking, ended }

class EggPhone {
  EggPhone._();

  static const slideTime = 0.8;
  static const popTime = 0.28;
  static const shown = 3;
  static const tilt = 0.82;
  static const spin = -0.62;
  static const depth = 0.00022;

  static double _sec(Duration d) => d.inMicroseconds / 1e6;

  static PhoneCallPiece? of(BuildContext context) => context
      .select<EasterEggController?, PhoneCallPiece?>((c) => c?.show?.phone);

  static PhoneStage stageAt(PhoneCallPiece piece, Duration at) {
    if (at < piece.ring) return PhoneStage.hidden;
    if (at < piece.answer) return PhoneStage.ringing;
    if (at < piece.end) return PhoneStage.talking;
    return PhoneStage.ended;
  }

  static double slideAt(
    PhoneCallPiece piece,
    Duration at, {
    bool still = false,
  }) {
    if (at < piece.ring) return 0;
    if (still) return 1;
    final x = (_sec(at) - _sec(piece.ring)) / slideTime;
    return Curves.easeInOutCubic.transform(x.clamp(0.0, 1.0));
  }

  static List<PhoneLine> linesAt(PhoneCallPiece piece, Duration at) => [
    for (final l in piece.lines)
      if (at >= piece.answer && l.at <= at) l,
  ];

  static bool asksToSave(PhoneCallPiece piece, Duration at) {
    final from = piece.saveAt;
    return from != null && at >= from;
  }

  static String clock(Duration d) {
    final s = d.isNegative ? 0 : d.inSeconds;
    final m = s ~/ 60;
    return '${m.toString().padLeft(2, '0')}:'
        '${(s % 60).toString().padLeft(2, '0')}';
  }

  static Offset buzz(PhoneCallPiece piece, Duration at, {bool still = false}) {
    if (still || stageAt(piece, at) != PhoneStage.ringing) return Offset.zero;
    final t = _sec(at - piece.ring);
    if (t % 0.7 > 0.45) return Offset.zero;
    return Offset(math.sin(t * 2 * math.pi * 26) * 2.4, 0);
  }

  static Matrix4 plane() => Matrix4.identity()
    ..setEntry(3, 2, depth)
    ..rotateX(tilt)
    ..rotateZ(spin);
}

class EggPhoneStage extends StatelessWidget {
  const EggPhoneStage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final piece = EggPhone.of(context);
    if (piece == null) return child;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return _PhoneStage(piece: piece, still: still, child: child);
  }
}

class _PhoneStage extends StatefulWidget {
  const _PhoneStage({
    required this.piece,
    required this.still,
    required this.child,
  });

  final PhoneCallPiece piece;
  final bool still;
  final Widget child;

  @override
  State<_PhoneStage> createState() => _PhoneStageState();
}

class _PhoneStageState extends EggAnimatedState<_PhoneStage>
    with EggSongTime<_PhoneStage> {
  @override
  bool get still => widget.still;

  @override
  void advance(double seconds) => tickSong(seconds);

  @override
  void didUpdateWidget(_PhoneStage oldWidget) {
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
    Duration now() => at ?? song;
    return Stack(
      fit: StackFit.expand,
      children: [
        Flow(
          delegate: PhoneSlideFlow(
            slide: () =>
                EggPhone.slideAt(widget.piece, now(), still: widget.still),
            repaint: frames,
          ),
          children: [widget.child],
        ),
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: PhonePainter(
                piece: widget.piece,
                position: now,
                still: widget.still,
                repaint: frames,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class PhoneSlideFlow extends FlowDelegate {
  PhoneSlideFlow({required this.slide, super.repaint});

  final double Function() slide;

  @override
  void paintChildren(FlowPaintingContext context) {
    final s = slide();
    if (s >= 1) return;
    final dx = -s * context.size.width * 1.2;
    context.paintChild(
      0,
      transform: Matrix4.translationValues(dx, 0, 0),
      opacity: 1 - s,
    );
  }

  @override
  bool shouldRepaint(PhoneSlideFlow oldDelegate) => false;
}

class PhonePainter extends CustomPainter {
  PhonePainter({
    required this.piece,
    required this.position,
    required Listenable repaint,
    this.still = false,
  }) : super(repaint: repaint);

  static const sideLayers = 9;

  final PhoneCallPiece piece;
  final Duration Function() position;
  final bool still;
  final Paint _paint = Paint()..isAntiAlias = true;
  final Map<(String, double, int, String), TextPainter> _texts = {};

  TextPainter _layout(
    String text,
    double size, {
    required Color color,
    FontWeight weight = FontWeight.w600,
    String family = 'Inter',
    double? width,
  }) {
    final key = (text, size, color.toARGB32() ^ weight.value, family);
    final painter = _texts.putIfAbsent(
      key,
      () => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: family,
            fontSize: size,
            fontWeight: weight,
            color: color,
            height: 1.2,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.left,
      ),
    );
    painter.layout(maxWidth: width ?? double.infinity);
    return painter;
  }

  void _centered(
    Canvas canvas,
    String text,
    double size,
    Offset center, {
    required Color color,
    FontWeight weight = FontWeight.w600,
    String family = 'Inter',
  }) {
    final p = _layout(text, size, color: color, weight: weight, family: family);
    p.paint(canvas, center - Offset(p.width / 2, p.height / 2));
  }

  void _icon(Canvas canvas, IconData icon, double size, Offset center) {
    _centered(
      canvas,
      String.fromCharCode(icon.codePoint),
      size,
      center,
      color: piece.text,
      weight: FontWeight.w400,
      family: icon.fontFamily ?? 'MaterialIcons',
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final at = position();
    final slide = EggPhone.slideAt(piece, at, still: still);
    if (slide <= 0) return;
    final stage = EggPhone.stageAt(piece, at);
    final w = size.width;
    final h = size.height;
    final pw = math.min(w * 0.46, h * 0.34);
    final ph = pw * 2.05;
    final center =
        Offset(w * 0.52 + (1 - slide) * w * 1.2, h * 0.66) +
        EggPhone.buzz(piece, at, still: still);
    final plane = EggPhone.plane().storage;
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: pw, height: ph),
      Radius.circular(pw * 0.17),
    );

    canvas
      ..save()
      ..translate(center.dx, center.dy + pw * 0.16)
      ..transform(plane);
    _paint
      ..color = const Color(0x66000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
    canvas
      ..drawRRect(body.inflate(pw * 0.02), _paint)
      ..restore();
    _paint.maskFilter = null;

    final side = Color.lerp(piece.body, const Color(0xFF000000), 0.35)!;
    for (var i = sideLayers; i >= 1; i--) {
      canvas
        ..save()
        ..translate(center.dx, center.dy + i * pw * 0.0085)
        ..transform(plane);
      _paint.color = Color.lerp(side, piece.body, i == sideLayers ? 0 : 0.2)!;
      canvas
        ..drawRRect(body, _paint)
        ..restore();
    }

    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..transform(plane);
    _paint.color = piece.body;
    canvas.drawRRect(body, _paint);
    _paint.color = const Color(0xFF050505);
    canvas.drawRRect(body.deflate(pw * 0.025), _paint);
    final screen = body.deflate(pw * 0.055);
    _paint.color = piece.screen;
    canvas.drawRRect(screen, _paint);
    _paint.color = const Color(0xFF000000);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(0, -ph / 2 + pw * 0.12),
          width: pw * 0.3,
          height: pw * 0.075,
        ),
        Radius.circular(pw * 0.04),
      ),
      _paint,
    );
    canvas.save();
    canvas.clipRRect(screen);
    _screen(canvas, stage, at, pw, ph);
    canvas
      ..restore()
      ..restore();

    _bubbles(canvas, size, at, stage);
  }

  void _screen(
    Canvas canvas,
    PhoneStage stage,
    Duration at,
    double pw,
    double ph,
  ) {
    final u = pw / 100;
    final soft = piece.text.withValues(alpha: 0.65);
    final t = at.inMicroseconds / 1e6;
    final avatar = Offset(0, -ph * 0.06);
    switch (stage) {
      case PhoneStage.hidden:
        return;
      case PhoneStage.ringing:
        _centered(
          canvas,
          'Incoming call',
          5.4 * u,
          Offset(0, -ph * 0.33),
          color: soft,
          weight: FontWeight.w500,
        );
        _centered(
          canvas,
          piece.number,
          9 * u,
          Offset(0, -ph * 0.26),
          color: piece.text,
          weight: FontWeight.w700,
        );
        for (var i = 0; i < 2; i++) {
          final k = still ? 0.5 : (t * 0.9 + i * 0.5) % 1;
          _paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4 * u
            ..color = piece.accent.withValues(alpha: 0.5 * (1 - k));
          canvas.drawCircle(avatar, 14 * u + 14 * u * k, _paint);
        }
        _paint.style = PaintingStyle.fill;
        _avatar(canvas, avatar, u);
        final hop = still ? 0.0 : math.max(0.0, math.sin(t * 6)) * 2.2 * u;
        _button(canvas, Offset(-24 * u, ph * 0.33), 10 * u, piece.decline);
        _icon(canvas, Icons.call_end, 10 * u, Offset(-24 * u, ph * 0.33));
        _button(canvas, Offset(24 * u, ph * 0.33 - hop), 10 * u, piece.accept);
        _icon(canvas, Icons.call, 10 * u, Offset(24 * u, ph * 0.33 - hop));
      case PhoneStage.talking:
        _centered(
          canvas,
          piece.number,
          9 * u,
          Offset(0, -ph * 0.32),
          color: piece.text,
          weight: FontWeight.w700,
        );
        _centered(
          canvas,
          EggPhone.clock(at - piece.answer),
          6 * u,
          Offset(0, -ph * 0.255),
          color: piece.accent,
          weight: FontWeight.w600,
        );
        _avatar(canvas, avatar, u);
        if (EggPhone.asksToSave(piece, at)) {
          _saveCard(canvas, Offset(0, ph * 0.13), pw, ph, u, soft);
        } else {
          final grey = piece.text.withValues(alpha: 0.16);
          const icons = [Icons.mic_off, Icons.dialpad, Icons.volume_up];
          for (var i = 0; i < 3; i++) {
            final c = Offset((i - 1) * 24 * u, ph * 0.17);
            _button(canvas, c, 8.5 * u, grey);
            _icon(canvas, icons[i], 8 * u, c);
          }
        }
        _button(canvas, Offset(0, ph * 0.34), 10 * u, piece.decline);
        _icon(canvas, Icons.call_end, 10 * u, Offset(0, ph * 0.34));
      case PhoneStage.ended:
        _centered(
          canvas,
          piece.number,
          9 * u,
          Offset(0, -ph * 0.32),
          color: piece.text,
          weight: FontWeight.w700,
        );
        _centered(
          canvas,
          '${piece.ended} · ${EggPhone.clock(piece.end - piece.answer)}',
          5.6 * u,
          Offset(0, -ph * 0.255),
          color: soft,
          weight: FontWeight.w500,
        );
        _avatar(canvas, avatar, u);
        _saveCard(canvas, Offset(0, ph * 0.24), pw, ph, u, soft);
    }
  }

  void _saveCard(
    Canvas canvas,
    Offset center,
    double pw,
    double ph,
    double u,
    Color soft,
  ) {
    final card = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: pw * 0.8, height: ph * 0.2),
      Radius.circular(6 * u),
    );
    _paint
      ..style = PaintingStyle.fill
      ..color = piece.text.withValues(alpha: 0.12);
    canvas.drawRRect(card, _paint);
    _centered(
      canvas,
      piece.save,
      6 * u,
      center + Offset(0, -ph * 0.06),
      color: piece.text,
      weight: FontWeight.w700,
    );
    _centered(
      canvas,
      piece.number,
      5 * u,
      center + Offset(0, -ph * 0.015),
      color: soft,
      weight: FontWeight.w500,
    );
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: center + Offset(0, ph * 0.05),
        width: pw * 0.36,
        height: 9 * u,
      ),
      Radius.circular(4.5 * u),
    );
    _paint.color = piece.accent;
    canvas.drawRRect(pill, _paint);
    _centered(
      canvas,
      'Save',
      5 * u,
      center + Offset(0, ph * 0.05),
      color: piece.screen,
      weight: FontWeight.w700,
    );
  }

  void _avatar(Canvas canvas, Offset c, double u) {
    _paint
      ..style = PaintingStyle.fill
      ..color = piece.text.withValues(alpha: 0.18);
    canvas.drawCircle(c, 14 * u, _paint);
    _icon(canvas, Icons.person, 18 * u, c);
  }

  void _button(Canvas canvas, Offset c, double r, Color color) {
    _paint
      ..style = PaintingStyle.fill
      ..color = color;
    canvas.drawCircle(c, r, _paint);
  }

  void _bubbles(Canvas canvas, Size size, Duration at, PhoneStage stage) {
    final lines = EggPhone.linesAt(piece, at);
    if (lines.isEmpty) return;
    final out = stage == PhoneStage.ended
        ? 1 - ((at - piece.end).inMicroseconds / 1e6).clamp(0.0, 1.0)
        : 1.0;
    if (out <= 0) return;
    final recent = lines.length > EggPhone.shown
        ? lines.sublist(lines.length - EggPhone.shown)
        : lines;
    final maxWidth = size.width * 0.78;
    var y = size.height * 0.03;
    for (final (i, line) in recent.indexed) {
      final age = (at - line.at).inMicroseconds / 1e6;
      final pop = still ? 1.0 : (age / EggPhone.popTime).clamp(0.0, 1.0);
      final newest = i == recent.length - 1;
      final alpha = (newest ? 1.0 : 0.55) * pop * out;
      final color = line.mine ? piece.accent : piece.bubble;
      final ink = line.mine ? piece.screen : piece.text;
      final p = _layout(
        line.text,
        15,
        color: ink,
        weight: FontWeight.w600,
        width: maxWidth - 28,
      );
      final bw = p.width + 28;
      final bh = p.height + 18;
      final x = line.mine ? size.width - bw : 0.0;
      final scale = 0.88 + 0.12 * Curves.easeOutBack.transform(pop);
      canvas
        ..save()
        ..translate(x + (line.mine ? bw : 0.0), y + bh)
        ..scale(scale)
        ..translate(line.mine ? -bw : 0.0, -bh);
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(0, 0, bw, bh),
        topLeft: const Radius.circular(18),
        topRight: const Radius.circular(18),
        bottomLeft: Radius.circular(line.mine ? 18 : 5),
        bottomRight: Radius.circular(line.mine ? 5 : 18),
      );
      canvas.saveLayer(
        Rect.fromLTWH(-2, -2, bw + 4, bh + 4),
        Paint()..color = Color.fromRGBO(0, 0, 0, alpha),
      );
      _paint
        ..style = PaintingStyle.fill
        ..color = color;
      canvas.drawRRect(rect, _paint);
      p.paint(canvas, const Offset(14, 9));
      canvas
        ..restore()
        ..restore();
      y += bh + 8;
    }
  }

  @override
  bool shouldRepaint(PhonePainter oldDelegate) =>
      oldDelegate.piece != piece || oldDelegate.still != still;
}
