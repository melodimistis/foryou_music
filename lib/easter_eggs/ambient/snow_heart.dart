import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../egg_entry.dart';
import 'snow_man.dart';
import 'snow_pile.dart';

typedef SnowHeartNews = ({
  bool given,
  bool broken,
  int stitches,
  double heat,
  double frost,
});

class SnowHeart extends SnowToy {
  SnowHeart(super.at);

  static const full = 18.0;
  static const worn = 0.4;
  static const arc = 170.0;
  static const buried = 26.0;
  static const _rise = 0.8;
  static const _fall = 1.6;

  double radius = full;
  double turn = 0;
  double split = 0;
  double heat = 0;
  double frost = 0;
  double cap = 0;
  double loose = 0;
  bool broken = false;
  int stitches = 0;
  SnowMan? wearer;
  SnowMan? bound;
  Offset? from;
  double flown = 0;
  double flight = 1;
  double _splitSpeed = 0;

  bool get flying => from != null;

  bool get free => !held && !flying && wearer == null;

  static SnowHeartNews read(SnowHeartStory story, Duration song) {
    int past(List<Duration> times) => times.where((t) => t <= song).length;
    double level(List<(Duration, Duration)> spans) {
      var most = 0.0;
      for (final (from, until) in spans) {
        final up = (song - from).inMicroseconds / 1e6 / _rise;
        final down = 1 - (song - until).inMicroseconds / 1e6 / _fall;
        most = math.max(most, math.min(up, down).clamp(0.0, 1.0));
      }
      return most;
    }

    final mended = past(story.mends);
    return (
      given: past(story.gives) > 0,
      broken: past(story.breaks) > mended,
      stitches: mended,
      heat: level(story.hot),
      frost: level(story.frozen),
    );
  }

  void give(double seconds, SnowMan? to, {Offset? start}) {
    wearer = null;
    bound = to;
    from = start ?? at;
    flown = 0;
    flight = seconds;
    velocity = Offset.zero;
  }

  void pin(SnowMan man) {
    wearer = man;
    bound = null;
    from = null;
    velocity = Offset.zero;
    man.bump(1.6);
  }

  void drop(Offset push) {
    wearer = null;
    bound = null;
    from = null;
    loose = 1.4;
    velocity = push;
  }

  static Offset pinOf(SnowMan man) {
    final chest = man.chest;
    return chest.at + Offset(-chest.radius * 0.42, -chest.radius * 0.1);
  }

  void step(double dt, double level) {
    loose = math.max(0, loose - dt);
    final man = wearer;
    final wanted = man == null ? full : man.chest.radius * worn;
    radius += (wanted - radius) * math.min(1, dt * 9);
    _splitSpeed += (((broken ? 1 : 0) - split) * 240 - _splitSpeed * 17) * dt;
    split = (split + _splitSpeed * dt).clamp(0.0, 1.25);
    final tilt = man == null ? (velocity.dx * 0.0016).clamp(-0.6, 0.6) : 0.0;
    turn += (tilt - turn) * math.min(1, dt * 7);
    if (free && velocity.distance < 60 && heat < 0.1) {
      cap = math.min(1, cap + dt * level / buried);
    } else {
      cap *= math.exp(-(heat > 0.1 ? 1.4 : 6) * dt);
    }
  }
}

class SnowHeartInk {
  SnowHeartInk(this.piece, this.story);

  final SnowPiece piece;
  final SnowHeartStory story;

  static const _tears = [
    Offset(0, -1.3),
    Offset(0, -0.46),
    Offset(0.17, -0.2),
    Offset(-0.15, 0.08),
    Offset(0.14, 0.36),
    Offset(-0.06, 0.64),
    Offset(0, 1.2),
  ];

  static final _shape = Path()
    ..moveTo(0, -0.46)
    ..cubicTo(-0.16, -1.02, -1.06, -1.0, -1.05, -0.26)
    ..cubicTo(-1.04, 0.3, -0.4, 0.62, -0.09, 0.93)
    ..quadraticBezierTo(0, 1.01, 0.09, 0.93)
    ..cubicTo(0.4, 0.62, 1.04, 0.3, 1.05, -0.26)
    ..cubicTo(1.06, -1.0, 0.16, -1.02, 0, -0.46)
    ..close();

  static Path _side(double x) {
    final path = Path()..moveTo(x, -1.3);
    for (final p in _tears) {
      path.lineTo(p.dx, p.dy);
    }
    path
      ..lineTo(x, 1.2)
      ..close();
    return Path.combine(PathOperation.intersect, _shape, path);
  }

  static final _halves = [_side(-1.4), _side(1.4)];

  static final _seam = Path()
    ..addPolygon(_tears.sublist(1, _tears.length - 1), false)
    ..lineTo(0, 0.97);

  static const _steps = 10;
  static final _caps = <int, Path>{};

  static Path _capOf(double share) {
    final step = (share * _steps).ceil().clamp(1, _steps);
    return _caps[step] ??= () {
      final below = _shape.transform(
        (Matrix4.translationValues(
          0.03,
          0.4 * step / _steps,
          0,
        )..scaleByDouble(1.06, 1, 1, 1)).storage,
      );
      return Path.combine(PathOperation.difference, _shape, below);
    }();
  }

  static double beatAt(double beat) {
    final t = beat / 2 % 1;
    double hump(double at) => math.exp(-math.pow((t - at) / 0.055, 2));
    return hump(0.08) + 0.6 * hump(0.26);
  }

  void draw(Canvas canvas, SnowHeart heart, double beat) {
    final torn = heart.split.clamp(0.0, 1.0);
    final alive = (1 - torn) * (1 - 0.8 * heart.frost);
    final size =
        heart.radius * (1 + (0.05 + 0.08 * heart.heat) * beatAt(beat) * alive);
    canvas
      ..save()
      ..translate(heart.at.dx, heart.at.dy);
    _glow(canvas, size, 0.16 * alive + 0.5 * heart.heat);
    canvas
      ..rotate(heart.turn)
      ..scale(size);
    if (heart.split < 0.02) {
      _body(canvas, heart, torn);
    } else {
      for (final (i, half) in _halves.indexed) {
        final way = i == 0 ? -1.0 : 1.0;
        canvas
          ..save()
          ..translate(way * 0.1 * heart.split, 0.95)
          ..rotate(way * 0.38 * heart.split)
          ..translate(0, -0.95)
          ..clipPath(half);
        _body(canvas, heart, torn);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  void _glow(Canvas canvas, double size, double alpha) {
    if (alpha < 0.02) return;
    final reach = size * 2.5;
    canvas.drawCircle(
      Offset.zero,
      reach,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          reach,
          [
            story.color.withValues(alpha: alpha),
            story.color.withValues(alpha: alpha * 0.4),
            story.color.withValues(alpha: 0),
          ],
          const [0.2, 0.5, 1],
        ),
    );
  }

  void _body(Canvas canvas, SnowHeart heart, double torn) {
    Color tone(Color base) => Color.lerp(
      Color.lerp(base, story.faded, 0.6 * torn),
      story.ice,
      0.72 * heart.frost,
    )!;
    const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
    final light = Color.lerp(story.color, white, 0.22 + 0.16 * heart.heat)!;
    final deep = Color.lerp(story.color, black, 0.42)!;
    canvas
      ..drawPath(
        _shape,
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(-0.38, -0.42),
            1.75,
            [tone(light), tone(story.color), tone(deep)],
            const [0, 0.42, 1],
          ),
      )
      ..drawOval(
        const Rect.fromLTWH(-0.78, -0.72, 0.5, 0.4),
        Paint()
          ..shader = ui.Gradient.radial(const Offset(-0.53, -0.52), 0.26, [
            white.withValues(alpha: 0.55 * (1 - 0.6 * torn)),
            white.withValues(alpha: 0),
          ]),
      );
    _sew(canvas, heart, tone(deep));
    if (heart.cap < 0.04) return;
    canvas.drawPath(
      _capOf(heart.cap),
      Paint()
        ..color = piece.color.withValues(alpha: SnowPile.ease(heart.cap * 5)),
    );
  }

  void _sew(Canvas canvas, SnowHeart heart, Color dark) {
    if (heart.stitches == 0 && heart.split < 0.02) return;
    canvas.drawPath(
      _seam,
      Paint()
        ..color = dark
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 0.075,
    );
    if (heart.split > 0.3) return;
    final thread = Paint()
      ..color = piece.color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.09;
    final count = math.min(heart.stitches, story.mends.length);
    final most = math.max(1, story.mends.length);
    for (var i = 0; i < count; i++) {
      final y = -0.3 + 1.0 * (i + 0.5) / most;
      final x = seamAt(y);
      final long = 0.21 * (1 - 0.45 * math.max(0, y));
      canvas.drawLine(
        Offset(x - long, y + 0.05),
        Offset(x + long, y - 0.05),
        thread,
      );
    }
  }

  static double seamAt(double y) {
    for (var i = 1; i < _tears.length; i++) {
      final a = _tears[i - 1], b = _tears[i];
      if (y > b.dy) continue;
      return a.dx + (b.dx - a.dx) * ((y - a.dy) / (b.dy - a.dy));
    }
    return 0;
  }
}
