import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../egg_entry.dart';
import 'snow_ink.dart';
import 'snow_pile.dart';

abstract class SnowToy {
  SnowToy(this.at);

  Offset at;
  Offset velocity = Offset.zero;
  bool held = false;
}

enum SnowWear {
  face(0.08),
  arms(0.18),
  scarf(0.14),
  buttons(0.26),
  hat(0.34);

  const SnowWear(this.delay);

  final double delay;
}

enum SnowManSize {
  small([21, 16], [SnowWear.face, SnowWear.arms], buttons: 0, sway: 0.066),
  medium(
    [27, 21],
    [SnowWear.face, SnowWear.arms, SnowWear.scarf, SnowWear.buttons],
    buttons: 2,
    sway: 0.05,
  ),
  large([29.5, 22.5, 17.5], SnowWear.values, buttons: 3, sway: 0.036);

  const SnowManSize(
    this.radii,
    this.wears, {
    required this.buttons,
    required this.sway,
  });

  final List<double> radii;
  final List<SnowWear> wears;
  final int buttons;
  final double sway;

  SnowManSize? get next => index + 1 < values.length ? values[index + 1] : null;
}

class SnowPart {
  SnowPart(this.radius, this.angle) : target = radius;

  double radius;
  double target;
  double angle;
  double speed = 0;
  double sag = 0;
  Offset slip = Offset.zero;
  Offset at = Offset.zero;

  double get up => radius * (1 - 0.75 * sag);

  double get down => radius * (1 - 0.85 * sag);
}

typedef SnowSpot = ({Offset at, double radius, double sag});

class SnowMan extends SnowToy {
  SnowMan(super.at, SnowPart body, SnowPart head, {required Offset headAt})
    : parts = [body, head] {
    _aim();
    _bring(head, headAt);
    bump(2.4);
  }

  static const crack = 0.5;
  static const flow = 1.9;
  static const rest = 6.0;
  static const fade = 0.9;
  static const dressing = 0.34;

  final List<SnowPart> parts;
  final _worn = {for (final w in SnowWear.values) w: 0.0};
  SnowManSize size = SnowManSize.small;
  SnowPart? bite;
  Offset grip = Offset.zero;
  bool grounded = false;
  double age = 0;
  double squash = 0;
  double lean = 0;
  double mounded = 0;
  double climb = 0;
  double? melting;
  double _squashSpeed = 0;

  SnowPart get head => parts.last;

  SnowSpot get face => _spot(1);

  SnowSpot get chest => _spot(2);

  SnowSpot _spot(int fromTop) {
    final a = parts[parts.length - fromTop];
    final b = parts[math.max(0, parts.length - fromTop - 1)];
    double mix(double from, double to) => from + (to - from) * climb;
    return (
      at: Offset.lerp(a.at, b.at, climb)!,
      radius: mix(a.radius, b.radius),
      sag: mix(a.sag, b.sag),
    );
  }

  bool get melts => melting != null;

  double get flowed => (((melting ?? 0) - crack) / flow).clamp(0.0, 1.0);

  double get faded =>
      (((melting ?? 0) - crack - flow - rest) / fade).clamp(0.0, 1.0);

  bool get gone => faded >= 1;

  double get tremble {
    final m = melting;
    if (m == null || m >= crack) return 0;
    return math.sin(m * 72) * 2 * m / crack;
  }

  double worn(SnowWear wear) => _worn[wear]!;

  void bump(double speed) => _squashSpeed += speed;

  void feed(SnowPart ball, Offset ballAt) {
    age = 0;
    bump(3);
    final next = size.next;
    if (next == null || next.radii.length == parts.length) {
      bite = ball..slip = ballAt - head.at;
    }
    if (next == null) {
      melting ??= 0;
      return;
    }
    size = next;
    if (next.radii.length > parts.length) {
      parts.add(ball);
      climb = 1;
      _bring(ball, ballAt);
    }
    _aim();
  }

  void _aim() {
    for (final (i, radius) in size.radii.indexed) {
      parts[i].target = radius;
    }
  }

  void _bring(SnowPart part, Offset from) {
    place();
    part.slip = from - part.at;
    place();
  }

  void step(double dt) {
    age += dt;
    for (final p in parts) {
      p.speed += ((p.target - p.radius) * 260 - p.speed * 18) * dt;
      p.radius += p.speed * dt;
      p.slip *= math.exp(-13 * dt);
    }
    final eaten = bite;
    if (eaten != null) {
      eaten
        ..radius *= math.exp(-9 * dt)
        ..slip *= math.exp(-11 * dt);
      if (eaten.radius < 3) bite = null;
    }
    final m = melting;
    final press = m != null && m < crack ? 0.17 * m / crack : 0.0;
    _squashSpeed += ((press - squash) * 320 - _squashSpeed * 15) * dt;
    squash = (squash + _squashSpeed * dt).clamp(-0.3, 0.4);
    lean *= math.exp(-7 * dt);
    climb *= math.exp(-11 * dt);
    for (final w in size.wears) {
      if (age < w.delay) continue;
      _worn[w] = math.min(1, _worn[w]! + dt / dressing);
    }
    if (m != null && (m < crack || grounded)) melting = m + dt;
    place();
  }

  void place() {
    final f = flowed;
    var y = at.dy;
    SnowPart? below;
    for (final (i, p) in parts.indexed) {
      p.sag = SnowPile.ease((f - i * 0.15) / 0.5);
      y -= below == null ? p.down * 0.92 : below.up + p.down * 0.72;
      p.at = Offset(at.dx, y);
      below = p;
    }
    final sunk =
        SnowPile.ease((f - 0.5) / 0.5) * (at.dy - y + parts.last.up + 4);
    for (final p in parts) {
      p.at += Offset(0, sunk) + p.slip;
    }
    final eaten = bite;
    if (eaten != null) eaten.at = head.at + eaten.slip;
  }
}

class SnowManInk {
  SnowManInk(this.piece) : _ink = SnowInk.of(piece);

  final SnowPiece piece;
  final SnowInk _ink;

  late final _coal = Paint()..color = piece.ink;
  late final _red = Paint()..color = piece.accent;
  late final _wool = Paint()..color = piece.cloth ?? piece.accent;
  late final _wood = Paint()
    ..color = Color.lerp(piece.ink, piece.shade, 0.6)!
    ..strokeCap = StrokeCap.round;

  static double _pop(double t) => Curves.easeOutBack.transform(t);

  void pose(Canvas canvas, SnowMan man, double beat) {
    final calm = 1 - SnowPile.ease((man.melting ?? 0) / 0.3);
    canvas
      ..translate(man.at.dx + man.tremble, man.at.dy)
      ..rotate(math.sin(beat) * man.size.sway * calm + man.lean)
      ..scale(1 + man.squash * 0.5, 1 - man.squash)
      ..translate(-man.at.dx, -man.at.dy);
  }

  void stand(Canvas canvas, SnowMan man, double beat, double floor) {
    canvas.save();
    if (man.melts) {
      canvas.clipRect(Rect.fromLTRB(-200, -200, 1e5, floor));
    }
    pose(canvas, man, beat);
    if (man.flowed < 0.3) _arms(canvas, man, null);
    final rough = 1 + 2.6 * man.flowed;
    for (final p in man.parts) {
      final eaten = man.bite;
      if (identical(p, man.head) && eaten != null) {
        _ink.ball(canvas, eaten.at, eaten.radius, eaten.angle);
      }
      _ink.ball(canvas, p.at, p.radius, p.angle, sag: p.sag, rough: rough);
    }
    if (!man.melts) _dress(canvas, man, null);
    canvas.restore();
  }

  void lie(Canvas canvas, SnowMan man, double beat, SnowRest rest) {
    if (!man.melts) return;
    final fading = man.faded > 0;
    if (fading) {
      canvas.saveLayer(
        Rect.fromCenter(center: man.at, width: 170, height: 150),
        Paint()..color = Color.fromRGBO(0, 0, 0, 1 - man.faded),
      );
    }
    canvas.save();
    pose(canvas, man, beat);
    if (man.flowed >= 0.3) _arms(canvas, man, rest);
    _dress(canvas, man, rest);
    canvas.restore();
    if (fading) canvas.restore();
  }

  void _dress(Canvas canvas, SnowMan man, SnowRest? rest) {
    _buttons(canvas, man, rest);
    _scarf(canvas, man, rest);
    _face(canvas, man, rest);
    _hat(canvas, man, rest);
  }

  void _put(
    Canvas canvas,
    SnowMan man,
    SnowRest? rest, {
    required Offset at,
    required Offset spot,
    required void Function() draw,
    double turn = 0,
    double lying = 0,
    double after = 0.42,
  }) {
    var place = at;
    var angle = turn;
    if (rest != null) {
      final t = ((man.flowed - after) / 0.36).clamp(0.0, 1.0);
      final to = rest.at(man.at.dx + spot.dx, spot.dy + 7 * man.faded);
      place = Offset(
        at.dx + (to.dx - at.dx) * SnowPile.ease(t),
        at.dy + (to.dy - at.dy) * t * t,
      );
      angle = turn + (lying - turn) * SnowPile.ease(t);
    }
    canvas
      ..save()
      ..translate(place.dx, place.dy)
      ..rotate(angle);
    draw();
    canvas.restore();
  }

  void _arms(Canvas canvas, SnowMan man, SnowRest? rest) {
    final show = _pop(man.worn(SnowWear.arms));
    if (show <= 0.01) return;
    final chest = man.chest;
    final r = chest.radius;
    final long = man.size == SnowManSize.small ? 0.78 : 1.0;
    final reach = Offset(r * 0.78, -r * 0.5) * (show * long);
    _wood.strokeWidth = math.max(1.6, r * 0.085);
    for (final side in const [-1.0, 1.0]) {
      final hand = Offset(reach.dx * side, reach.dy);
      _put(
        canvas,
        man,
        rest,
        at:
            chest.at +
            Offset(
              side * r * 0.8 * (1 + 0.45 * chest.sag),
              -r * 0.35 * (1 - 0.8 * chest.sag),
            ),
        spot: Offset(side * 37, 3),
        lying: side * (side < 0 ? 0.1 : -0.12),
        after: 0.3,
        draw: () {
          canvas
            ..drawLine(Offset.zero, hand, _wood)
            ..drawLine(
              hand * 0.62,
              hand + Offset(-side * r * 0.06, -r * 0.24) * show,
              _wood,
            );
          if (man.size != SnowManSize.large) return;
          canvas.drawLine(
            hand * 0.74,
            hand + Offset(side * r * 0.12, r * 0.12) * show,
            _wood,
          );
        },
      );
    }
  }

  void _buttons(Canvas canvas, SnowMan man, SnowRest? rest) {
    final show = _pop(man.worn(SnowWear.buttons));
    if (show <= 0.01) return;
    final chest = man.chest;
    final r = chest.radius;
    const spots = [Offset(20, 9), Offset(28, 15), Offset(-15, 21)];
    for (var i = 0; i < man.size.buttons; i++) {
      final y = r * (man.size.buttons == 2 ? 0.02 + 0.4 * i : 0.4 * i - 0.12);
      _put(
        canvas,
        man,
        rest,
        at: chest.at + Offset(0, y * (1 - 0.8 * chest.sag)),
        spot: spots[i],
        after: 0.3 + i * 0.04,
        draw: () => canvas.drawCircle(Offset.zero, r * 0.085 * show, _coal),
      );
    }
  }

  void _scarf(Canvas canvas, SnowMan man, SnowRest? rest) {
    final show = _pop(man.worn(SnowWear.scarf));
    if (show <= 0.01) return;
    final head = man.face;
    final r = head.radius;
    final drop = SnowPile.ease((man.flowed - 0.45) / 0.3);
    _put(
      canvas,
      man,
      rest,
      at: head.at + Offset(0, r * 0.82 * (1 - 0.8 * head.sag)),
      spot: const Offset(-24, 9),
      lying: -0.5,
      draw: () {
        canvas
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: r * 1.65 * show,
                height: r * 0.36,
              ),
              Radius.circular(r * 0.18),
            ),
            _wool,
          )
          ..translate(r * 0.48, 0)
          ..rotate(-1.25 * drop)
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(-r * 0.18, 0, r * 0.36, r * 0.85 * show),
              Radius.circular(r * 0.1),
            ),
            _wool,
          );
      },
    );
  }

  void _face(Canvas canvas, SnowMan man, SnowRest? rest) {
    final show = _pop(man.worn(SnowWear.face));
    if (show <= 0.01) return;
    final head = man.face;
    final r = head.radius;
    final young = man.size == SnowManSize.small;
    final fear = SnowPile.ease((man.melting ?? 0) / 0.16);
    Offset on(double x, double y) =>
        head.at +
        Offset(x * r * (1 + 0.5 * head.sag), y * r * (1 - 0.8 * head.sag));
    void coal(Offset at, double size, Offset spot, Paint paint) => _put(
      canvas,
      man,
      rest,
      at: at,
      spot: spot,
      draw: () => canvas.drawCircle(Offset.zero, r * size * show, paint),
    );

    final eye = (young ? 0.12 : 0.1) * (1 + 0.35 * fear);
    final wide = young ? 0.37 : 0.32, high = young ? 0.0 : -0.1;
    coal(on(-wide, high), eye, const Offset(-6, 13), _coal);
    coal(on(wide, high), eye, const Offset(7, 14), _coal);
    coal(on(0, high + 0.22), 0.14, const Offset(0, 19), _red);
    final talk = show * (1 - SnowPile.ease((man.flowed - 0.2) / 0.25));
    if (talk > 0.01) {
      if (fear > 0.5) {
        canvas.drawCircle(on(0, high + 0.58), r * 0.11 * talk, _coal);
      } else {
        final dots = young ? 1 : 2;
        for (var i = -dots; i <= dots; i++) {
          canvas.drawCircle(
            on(i * 0.17, high + 0.6 - (young ? 0.05 : 0.035) * i * i),
            r * (young ? 0.055 : 0.05) * talk,
            _coal,
          );
        }
      }
    }
    final twig = young ? show : 0.0;
    if (twig <= 0.01) return;
    final top = on(0.06, -0.93);
    _wood.strokeWidth = math.max(1.4, r * 0.1);
    canvas
      ..drawLine(top, top + Offset(r * 0.03, -r * 0.42) * twig, _wood)
      ..drawLine(
        top + Offset(0, -r * 0.18) * twig,
        top + Offset(-r * 0.2, -r * 0.4) * twig,
        _wood,
      );
  }

  void _hat(Canvas canvas, SnowMan man, SnowRest? rest) {
    final worn = man.worn(SnowWear.hat);
    if (worn <= 0.01) return;
    final head = man.head;
    final r = head.radius;
    final fall = Curves.bounceOut.transform(worn);
    _put(
      canvas,
      man,
      rest,
      at: head.at + Offset(0, -head.up * 0.6 - 40 * (1 - fall)),
      spot: const Offset(2, 3),
      turn: -0.12,
      lying: -0.24,
      draw: () => _drawHat(canvas, r, math.min(1, worn * 5)),
    );
  }

  void _drawHat(Canvas canvas, double r, double show) {
    canvas.scale(show);
    final cone = Path()
      ..moveTo(-r * 0.68, 0)
      ..quadraticBezierTo(-r * 0.45, -r * 1.05, r * 0.25, -r * 1.05)
      ..quadraticBezierTo(r * 0.95, -r * 0.95, r * 1.0, -r * 0.3)
      ..quadraticBezierTo(r * 0.75, -r * 0.62, r * 0.55, -r * 0.55)
      ..quadraticBezierTo(r * 0.66, -r * 0.25, r * 0.68, 0)
      ..close();
    canvas.drawPath(cone, _wool);
    final brim = r * 1.6;
    _ink
      ..drift(
        canvas,
        runs: [SnowRun(0, 7, 0, brim)],
        step: brim / 8,
        left: -brim / 2,
        under: (_) => r * 0.18,
        tall: (_) => r * 0.36,
        soft: 0.8,
        shadow: 0.24,
        reach: r * 0.14,
        depth: r * 0.42,
        blunt: r * 0.18,
      )
      ..ball(canvas, Offset(r, -r * 0.27), r * 0.19, 0.8);
  }
}

class SnowRest {
  const SnowRest({
    required this.width,
    required this.floor,
    required this.surface,
  });

  final double width;
  final double floor;
  final double Function(double x) surface;

  Offset at(double x, double deep) {
    final near = x.clamp(8.0, math.max(8.0, width - 8)).toDouble();
    return Offset(near, math.min(surface(near) + deep, floor - 4));
  }
}
