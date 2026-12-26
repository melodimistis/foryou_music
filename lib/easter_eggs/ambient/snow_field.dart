import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../egg_entry.dart';
import 'snow_heart.dart';
import 'snow_man.dart';
import 'snow_pile.dart';

class SnowBall extends SnowToy {
  SnowBall({required Offset at, required this.radius}) : super(at);

  double radius;
  double angle = 0;
  double loose = 0;
}

class SnowClump {
  SnowClump(this.at, this.velocity, this.radius);

  Offset at;
  Offset velocity;
  double radius;
}

class SnowPuff {
  SnowPuff(this.at, this.velocity, this.radius, this.life);

  Offset at;
  Offset velocity;
  final double radius;
  final double life;
  double age = 0;

  double get left => (1 - age / life).clamp(0.0, 1.0);
}

class SnowSlide {
  SnowSlide({
    required this.at,
    required this.scale,
    required this.step,
    required this.runs,
    required this.base,
    required this.heights,
    required this.glow,
    required this.push,
    required int seed,
  }) {
    final noise = SnowNoise(seed);
    for (var i = 0; i < heights.length; i++) {
      _lump[i] = noise(50 + i * step / 9) + 0.5;
      _speed[i] = 0.7 + 0.6 * noise(50 + i * step / 18);
    }
  }

  static const life = 0.55;
  static const gravity = 760.0;

  final Offset at;
  final double scale;
  final double step;
  final List<SnowRun> runs;
  final Float32List base;
  final Float32List heights;
  final double glow;
  final Offset push;
  late final _lump = Float32List(heights.length);
  late final _speed = Float32List(heights.length);
  double age = 0;

  Offset get shift => push * age;

  double partAt(int i) => SnowPile.ease((_lump[i] - 2.3 * age / life) * 2.6);

  double fallAt(int i) =>
      gravity / 2 * age * age * _speed[i] - heights[i] * (1 - partAt(i)) / 2;

  double tallAt(int i) => heights[i] * partAt(i);

  double lightAt(int i) => glow * (1 - age / life * 0.3);
}

class SnowFlake {
  Offset at = Offset.zero;
  Offset push = Offset.zero;
  double depth = 1;
  double phase = 0;
  bool alive = false;
}

sealed class SnowGrab {
  const SnowGrab();
}

class GrabBall extends SnowGrab {
  const GrabBall(this.ball);

  final SnowBall ball;
}

class GrabMan extends SnowGrab {
  const GrabMan(this.man);

  final SnowMan man;
}

class GrabHeart extends SnowGrab {
  const GrabHeart(this.heart);

  final SnowHeart heart;
}

class GrabSnow extends SnowGrab {
  const GrabSnow({required this.sideways});

  final bool sideways;
}

class SnowField {
  SnowField({math.Random? random}) : _random = random ?? math.Random();

  static const maxFlakes = 80;
  static const maxClumps = 80;
  static const maxPuffs = 200;
  static const maxSlides = 40;
  static const maxBalls = 6;
  static const maxMen = 4;
  static const maxRadius = 22.0;
  static const minRadius = 9.0;
  static const minBody = 14.0;
  static const packed = 0.55;
  static const smash = 1500.0;
  static const fingerReach = 64.0;
  static const brushReach = 15.0;
  static const coverTime = 32.0;
  static const groundTime = 12.0;
  static const groundRest = 0.2;
  static const wordTime = 1.7;
  static const moundSnow = 1150.0;
  static const moundWide = 26.0;
  static const moundMost = 2.5;
  static const heartSpot = 0.925;
  static const _heartGravity = 1100.0;
  static const softShake = 5.0;
  static const crumble = 3.0;
  static const topple = 7.0;
  static const _ballGravity = 1700.0;
  static const _clumpGravity = 900.0;

  final math.Random _random;
  final piles = <SnowPile>{};
  final flakes = [for (var i = 0; i < maxFlakes; i++) SnowFlake()];
  final clumps = <SnowClump>[];
  final puffs = <SnowPuff>[];
  final slides = <SnowSlide>[];
  final balls = <SnowBall>[];
  final men = <SnowMan>[];
  SnowHeart? heart;
  Duration _told = Duration.zero;
  final _fingers = <int, (Offset, Offset)>{};

  SnowPiece? piece;
  Size size = Size.zero;
  double floor = 0;
  double level = 1;
  double pace = 1;
  double settled = 0;
  bool moving = true;
  double time = 0;
  double stir = 0;
  double _untilCrumble = 0;
  Offset gust = Offset.zero;
  SnowPile? ground;

  double _between(double a, double b) => a + (b - a) * _random.nextDouble();

  void begin(SnowPiece next) {
    piece = next;
    settled = 0;
    time = 0;
    stir = 0;
    gust = Offset.zero;
    _clearLoose();
    _fingers.clear();
    ground = null;
    for (final f in flakes) {
      f.alive = false;
    }
    if (!size.isEmpty) layout(size, floor);
  }

  void end() {
    piece = null;
    _clearLoose();
    _fingers.clear();
  }

  void _clearLoose() {
    clumps.clear();
    puffs.clear();
    slides.clear();
    balls.clear();
    men.clear();
    heart = null;
    _told = Duration.zero;
  }

  void layout(Size next, double floorAt) {
    final same = next == size && floorAt == floor && this.ground != null;
    size = next;
    floor = floorAt;
    final p = piece;
    if (same || p == null || next.isEmpty) return;
    final ground = this.ground ??= SnowPile(
      lay: SnowLay.cap,
      limit: p.depth,
      seed: 3,
      keep: groundRest,
    );
    ground.rest(next.width, open: true);
    ground.area = Rect.fromLTWH(0, floor, next.width, 0);
    for (final b in balls) {
      b.at = Offset(
        b.at.dx.clamp(b.radius, math.max(b.radius, next.width - b.radius)),
        math.min(b.at.dy, floor - b.radius),
      );
    }
    final h = heart;
    if (h != null && h.free) h.at = _heartRest(h, h.at.dx);
    men.removeWhere((m) => m.flowed > 0);
    for (final m in men) {
      m
        ..at = Offset(_inside(m, m.at.dx), math.min(m.at.dy, floor))
        ..place();
    }
  }

  double _inside(SnowMan man, double x) {
    final r = man.parts.first.radius;
    return x.clamp(r, math.max(r, size.width - r));
  }

  void settle() {
    settled = 0.7;
    clumps.clear();
    puffs.clear();
    slides.clear();
    men.removeWhere((m) => m.melts);
    ground?.fill(settled);
    _settleHeart();
    for (final p in piles) {
      p.fill(settled);
    }
    final count = piece?.flakes ?? 0;
    for (var i = 0; i < flakes.length; i++) {
      final f = flakes[i];
      _wake(f, anywhere: true);
      f.alive = i < count;
    }
  }

  void attach(SnowPile pile) {
    piles.add(pile);
    if (pile.lay != SnowLay.word && settled > 0) pile.fill(settled * 0.9);
  }

  void detach(SnowPile pile) {
    if (!piles.remove(pile)) return;
    if (piece != null && moving) shed(pile, 1);
  }

  double groundAt(double x) => floor - (ground?.heightAt(x) ?? 0) * 0.7;

  double surfaceAt(double x) => floor - (ground?.heightAt(x) ?? 0);

  void _wake(SnowFlake f, {bool anywhere = false}) {
    f
      ..alive = true
      ..depth = _between(0.45, 1)
      ..phase = _between(0, math.pi * 2)
      ..push = Offset.zero
      ..at = Offset(
        _between(-20, size.width + 20),
        anywhere ? _between(0, size.height) : _between(-60, -6),
      );
  }

  void step(double dt, {Offset origin = Offset.zero, bool scan = true}) {
    final p = piece;
    if (p == null || size.isEmpty) return;
    time += dt;
    if (scan) {
      for (final pile in piles) {
        pile.area = pile.locate?.call()?.shift(-origin);
      }
    }
    _stepShake(dt);
    _stepFlakes(p, dt);
    _stepLoose(dt);
    _stepPiles(p, dt);
    _stepBalls(dt);
    _stepMen(dt);
    _stepHeart(dt);
  }

  void _stepShake(double dt) {
    gust *= math.exp(-2.6 * dt);
    stir *= math.exp(-1.5 * dt);
    _untilCrumble -= dt;
  }

  void _stepFlakes(SnowPiece p, double dt) {
    final wanted = (math.min(p.flakes, maxFlakes) * level).round();
    var alive = 0;
    for (final f in flakes) {
      if (f.alive) alive++;
    }
    var births = dt * wanted / 5 + _births;
    for (final f in flakes) {
      if (!f.alive) {
        if (births < 1 || alive >= wanted) continue;
        births -= 1;
        alive++;
        _wake(f);
        continue;
      }
      final before = f.at;
      for (final (at, speed) in _fingers.values) {
        final away = f.at - at;
        final d = away.distance;
        if (d >= fingerReach || d < 0.01) continue;
        final near = 1 - d / fingerReach;
        f.push += away / d * (900 * near * dt) + speed * (near * 6 * dt);
      }
      if (f.push.distance > 600) f.push = f.push / f.push.distance * 600;
      f.push *= math.exp(-2.2 * dt);
      final fall = (38 + 62 * f.depth) * p.speed * pace;
      final sway = math.sin(time * 1.1 + f.phase) * 16 * f.depth * pace;
      f.at += (Offset(sway, fall) + f.push + gust * f.depth) * dt;
      if (f.depth < 0.75 && f.at.dy > before.dy && _landed(f, before)) {
        f.alive = false;
        continue;
      }
      final x = f.at.dx.clamp(0.0, size.width);
      if (f.at.dy > groundAt(x)) {
        ground?.land(x, 0.7);
        f.alive = false;
      } else if (f.at.dx < -30) {
        f.at = Offset(size.width + 28, f.at.dy);
      } else if (f.at.dx > size.width + 30) {
        f.at = Offset(-28, f.at.dy);
      } else if (f.at.dy < -90) {
        f.at = Offset(f.at.dx, -90);
      }
    }
    _births = math.min(births, 1);
  }

  double _births = 0;

  bool _landed(SnowFlake f, Offset before) {
    for (final pile in piles) {
      final area = pile.area;
      if (area == null || f.at.dx < area.left || f.at.dx > area.right) continue;
      final x = (f.at.dx - area.left) / pile.scale;
      if (!pile.holds(x)) continue;
      final top = area.top + pile.surfaceAt(x) * pile.scale;
      if (before.dy <= top && f.at.dy >= top) {
        pile.land(x, pile.lay == SnowLay.word ? 0.7 : 1.1);
        return true;
      }
    }
    return false;
  }

  void _stepLoose(double dt) {
    for (var i = clumps.length - 1; i >= 0; i--) {
      final c = clumps[i];
      c.velocity += Offset(gust.dx * 1.5 * dt, _clumpGravity * dt);
      c.at += c.velocity * dt;
      final x = c.at.dx.clamp(0.0, size.width);
      if (c.at.dy < groundAt(x)) continue;
      ground?.land(x, c.radius * 0.45);
      _puff(Offset(x, groundAt(x) - 1), Offset(_between(-30, 30), -40));
      clumps.removeAt(i);
    }
    final drag = math.exp(-3.2 * dt);
    puffs.removeWhere((f) {
      f.age += dt;
      f.velocity =
          f.velocity * drag +
          Offset(
            gust.dx * dt + math.sin(time * 3 + f.life * 40) * 60 * dt,
            170 * dt,
          );
      f.at += f.velocity * dt;
      return f.age >= f.life || f.at.dy > floor;
    });
    slides.removeWhere((slide) => (slide.age += dt) >= SnowSlide.life);
  }

  void _stepPiles(SnowPiece p, double dt) {
    final share = dt * level * pace;
    settled = math.min(1, settled + share / coverTime);
    for (final pile in piles) {
      pile
        ..grow(share / (pile.lay == SnowLay.word ? wordTime : coverTime))
        ..relax(dt);
    }
    ground
      ?..grow(share / groundTime)
      ..relax(dt);
  }

  void shed(SnowPile pile, double share, {Offset push = Offset.zero}) {
    final area = pile.area;
    if (area != null && pile.tallest * share > 0.7) {
      final count = pile.count;
      final heights = Float32List(count), base = Float32List(count);
      var loose = 0.0;
      for (var i = 0; i < count; i++) {
        final h = pile.height(i);
        heights[i] = h * share;
        base[i] = pile.base[i] - h * (1 - share);
        loose += heights[i] * pile.step;
      }
      if (slides.length < maxSlides) {
        slides.add(
          SnowSlide(
            at: area.topLeft,
            scale: pile.scale,
            step: pile.step,
            runs: pile.runs,
            base: base,
            heights: heights,
            glow: pile.glow,
            push: push,
            seed: _random.nextInt(997),
          ),
        );
      }
      final specks = (loose / 20).clamp(5, 26).round();
      for (var k = 0; k < specks; k++) {
        final i = _random.nextInt(count);
        if (heights[i] < 0.8) continue;
        final at =
            area.topLeft +
            Offset(
                  (i + 0.5) * pile.step,
                  base[i] - heights[i] * _between(0, 1),
                ) *
                pile.scale;
        final away = push + Offset(_between(-26, 26), _between(-30, 60));
        if (k % 4 == 0) {
          _throw(at, away, _between(1.2, math.max(1.4, heights[i] * 0.45)));
        } else {
          _puff(at, away);
        }
      }
    }
    pile.thin(share);
  }

  void _throw(Offset at, Offset velocity, double radius) {
    if (clumps.length >= maxClumps) return;
    clumps.add(SnowClump(at, velocity, radius));
  }

  void _puff(Offset at, Offset velocity) {
    if (puffs.length >= maxPuffs) return;
    puffs.add(SnowPuff(at, velocity, _between(0.7, 1.5), _between(0.45, 1.1)));
  }

  void knock(double share) {
    for (final pile in piles) {
      shed(pile, share, push: gust * 0.3);
    }
    final h = heart;
    for (final SnowToy toy in [...balls, ...men, if (h != null && h.free) h]) {
      if (toy.held) continue;
      toy.velocity += Offset(gust.dx * 0.5 + _between(-40, 40), -300 * share);
    }
  }

  void jolt(Offset pull) {
    final force = pull.distance;
    if (piece == null || force < softShake) return;
    gust += pull * 9;
    if (gust.distance > 620) gust = gust / gust.distance * 620;
    stir = math.min(12, stir + force * 0.02);
    if (stir < crumble || _untilCrumble > 0) return;
    _untilCrumble = 0.3;
    if (stir >= topple) {
      for (final m in [...men]) {
        if (!m.held && !m.melts) _topple(m);
      }
    }
    knock(0.45);
  }

  SnowPile? _pileAt(Offset at, double slop) {
    for (final pile in piles) {
      if (_touches(pile, at, slop)) return pile;
    }
    return null;
  }

  bool _touches(SnowPile pile, Offset at, double slop) {
    final area = pile.area;
    if (area == null || at.dx < area.left || at.dx > area.right) return false;
    final x = (at.dx - area.left) / pile.scale;
    if (pile.heightAt(x) < 1) return false;
    return at.dy > area.top + pile.surfaceAt(x) * pile.scale - slop &&
        at.dy < area.top + pile.baseAt(x) * pile.scale + slop;
  }

  SnowGrab? probe(Offset at) {
    if (piece == null) return null;
    final h = heart;
    if (h != null && !h.held) {
      final slack = h.wearer == null ? 10 : 3;
      if ((h.at - at).distance <= h.radius + slack) return GrabHeart(h);
    }
    for (final b in balls.reversed) {
      if (!b.held && (b.at - at).distance <= b.radius + 12) return GrabBall(b);
    }
    for (final m in men.reversed) {
      if (m.held || m.melts) continue;
      if (m.parts.any((p) => (p.at - at).distance <= p.radius + 8)) {
        return GrabMan(m);
      }
    }
    final ground = this.ground;
    if (ground != null &&
        at.dy > groundAt(at.dx) - 12 &&
        ground.fullness > groundRest * 0.5) {
      return const GrabSnow(sideways: false);
    }
    final pile = _pileAt(at, 9);
    if (pile != null && pile.lay != SnowLay.word && pile.tallest > 3) {
      return const GrabSnow(sideways: true);
    }
    return null;
  }

  SnowToy? grab(SnowGrab grab, Offset at) {
    switch (grab) {
      case GrabBall(:final ball):
        if (!balls.contains(ball)) return null;
        return ball
          ..held = true
          ..velocity = Offset.zero;
      case GrabMan(:final man):
        if (!men.contains(man) || man.melts) return null;
        return man
          ..held = true
          ..grip = man.at - at
          ..velocity = Offset.zero;
      case GrabHeart(:final heart):
        if (!identical(heart, this.heart)) return null;
        return heart
          ..drop(Offset.zero)
          ..loose = 0
          ..held = true;
      case GrabSnow():
        if (balls.length >= maxBalls) return null;
        final ball = SnowBall(at: at, radius: minRadius)..held = true;
        balls.add(ball);
        return ball;
    }
  }

  void drag(SnowToy toy, Offset to) {
    if (toy is SnowMan) _carry(toy, to);
    if (toy is SnowBall) roll(toy, to);
    if (toy is SnowHeart) {
      final rest = _heartRest(toy, to.dx);
      toy.at = Offset(rest.dx, math.min(to.dy, rest.dy));
    }
  }

  void _carry(SnowMan man, Offset to) {
    final x = _inside(man, to.dx + man.grip.dx);
    final moved = x - man.at.dx;
    man
      ..at = Offset(x, math.min(to.dy + man.grip.dy, groundAt(x)))
      ..lean = (man.lean + moved * 0.004).clamp(-0.2, 0.2)
      ..place();
  }

  void roll(SnowBall ball, Offset to) {
    final right = math.max(ball.radius, size.width - ball.radius);
    final x = to.dx.clamp(ball.radius, right).toDouble();
    final rest = groundAt(x) - ball.radius * 0.92;
    final next = Offset(x, math.min(to.dy, rest));
    final moved = next - ball.at;
    ball.at = next;
    ball.angle += moved.dx / ball.radius;
    var gained = 0.0;
    if (next.dy + ball.radius >= groundAt(x) - 6) {
      gained += (ground?.take(x, ball.radius * 0.5) ?? 0) + moved.distance * 5;
    }
    for (final pile in piles) {
      if (!_touches(pile, next, ball.radius)) continue;
      final area = pile.area!;
      gained +=
          pile.take((next.dx - area.left) / pile.scale, ball.radius * 0.6) +
          moved.distance * 4;
    }
    if (gained <= 0) return;
    if (moved.distance > 2 && _random.nextDouble() < 0.35) {
      _puff(
        next + Offset(_between(-0.6, 0.6) * ball.radius, ball.radius * 0.7),
        Offset(-moved.dx * 6 + _between(-20, 20), _between(-70, -20)),
      );
    }
    ball.radius = math.min(
      maxRadius,
      math.sqrt(ball.radius * ball.radius + gained * packed / math.pi),
    );
  }

  void release(SnowToy toy, Offset velocity) {
    final speed = velocity.distance;
    toy
      ..held = false
      ..velocity = speed > 2600 ? velocity / speed * 2600 : velocity;
    if (toy is! SnowBall) return;
    for (final m in men) {
      if (m.melts || m.held) continue;
      final near = m.parts.any(
        (p) => (p.at - toy.at).distance < p.radius + toy.radius * 0.6,
      );
      if (near) return _feed(m, toy);
    }
  }

  void _stepBalls(double dt) {
    for (final b in [...balls]) {
      if (!balls.contains(b)) continue;
      b.loose = math.max(0, b.loose - dt);
      if (b.held) continue;
      b.velocity += Offset(0, _ballGravity * dt);
      b.at += b.velocity * dt;
      final right = math.max(b.radius, size.width - b.radius);
      if (b.at.dx < b.radius || b.at.dx > right) {
        if (b.velocity.distance > smash) {
          _smash(b);
          continue;
        }
        b.at = Offset(b.at.dx.clamp(b.radius, right), b.at.dy);
        b.velocity = Offset(-b.velocity.dx * 0.4, b.velocity.dy);
      }
      if (_lands(b)) continue;
      final rest = groundAt(b.at.dx) - b.radius * 0.92;
      if (b.at.dy >= rest) {
        b.at = Offset(b.at.dx, rest);
        final bounce = b.velocity.dy > 260 ? -b.velocity.dy * 0.22 : 0.0;
        b.velocity = Offset(b.velocity.dx * math.exp(-1.6 * dt), bounce);
        b.angle += b.velocity.dx * dt / b.radius;
      }
    }
    _separate();
  }

  bool _lands(SnowBall falling) {
    if (falling.velocity.dy <= 0 || falling.loose > 0) return false;
    bool over(Offset at, double radius) {
      final gap = falling.at - at;
      return gap.dy < -radius * 0.4 &&
          gap.dx.abs() <= radius * 0.9 &&
          gap.distance <= falling.radius + radius;
    }

    for (final m in men) {
      if (m.held || m.melts || !over(m.head.at, m.head.radius)) continue;
      _feed(m, falling);
      return true;
    }
    if (men.where((m) => !m.melts).length >= maxMen) return false;
    for (final b in balls) {
      if (identical(b, falling) || b.held || b.radius < minBody) continue;
      if (!over(b.at, b.radius)) continue;
      _build(b, falling);
      return true;
    }
    return false;
  }

  void _build(SnowBall body, SnowBall head) {
    balls
      ..remove(body)
      ..remove(head);
    men.add(
      SnowMan(
        body.at + Offset(0, body.radius * 0.92),
        SnowPart(body.radius, body.angle),
        SnowPart(head.radius, head.angle),
        headAt: head.at,
      ),
    );
    _poof(Offset.lerp(body.at, head.at, 0.5)!, 12);
  }

  void _feed(SnowMan man, SnowBall ball) {
    if (ball.radius < minBody) return _smash(ball);
    balls.remove(ball);
    _poof(Offset.lerp(man.head.at, ball.at, 0.5)!, 16);
    man.feed(SnowPart(ball.radius, ball.angle), ball.at);
  }

  void _poof(Offset at, int count) {
    for (var i = 0; i < count; i++) {
      final way = Offset.fromDirection(
        i / count * math.pi * 2 + _between(-0.2, 0.2),
      );
      _puff(
        at + way * _between(6, 14),
        Offset(way.dx * _between(70, 190), way.dy * _between(40, 120) - 30),
      );
    }
  }

  void _stepMen(double dt) {
    for (final m in men) {
      if (!m.held && m.flowed == 0) _fall(m, dt);
      final before = m.melting;
      m.step(dt);
      final now = m.melting;
      if (before != null && now != null) _melt(m, before, now);
    }
    men.removeWhere((m) => m.gone);
    _separateMen();
  }

  void _fall(SnowMan man, double dt) {
    man
      ..velocity += Offset(0, _ballGravity * dt)
      ..at += man.velocity * dt;
    final x = _inside(man, man.at.dx);
    if (x != man.at.dx) {
      man
        ..at = Offset(x, man.at.dy)
        ..velocity = Offset(-man.velocity.dx * 0.4, man.velocity.dy);
    }
    final rest = groundAt(x);
    man.grounded = man.at.dy >= rest - 1;
    if (man.at.dy < rest) return;
    final hit = man.velocity.dy;
    man
      ..at = Offset(x, rest)
      ..velocity = Offset(man.velocity.dx * math.exp(-5 * dt), 0);
    if (hit < 260) return;
    man.bump(math.min(4.5, hit / 330));
    for (final side in const [-1.0, 1.0]) {
      for (var i = 0; i < 5; i++) {
        _puff(
          Offset(x + side * man.parts.first.radius * 0.7, rest - 3),
          Offset(side * _between(30, 150), _between(-90, -10)),
        );
      }
    }
  }

  void _melt(SnowMan man, double before, double now) {
    if (before < SnowMan.crack && now >= SnowMan.crack) {
      for (final p in man.parts) {
        _shatter(p.at, p.radius, (p.radius * 0.45).round());
      }
    }
    final risen = SnowPile.ease((man.flowed - 0.15) / 0.7);
    if (risen > man.mounded) {
      ground?.heap(
        man.at.dx,
        moundSnow * (risen - man.mounded),
        wide: moundWide,
        most: moundMost,
      );
      man.mounded = risen;
    }
    if (man.flowed <= 0 || man.flowed > 0.75) return;
    final part = man.parts[_random.nextInt(man.parts.length)];
    if (_random.nextDouble() < (now - before) * 60) {
      final side = _random.nextBool() ? 1.0 : -1.0;
      final from = part.at + Offset(side * part.radius * 0.9, 0);
      final away = Offset(side * _between(10, 80), _between(-60, 10));
      _random.nextInt(3) == 0
          ? _throw(from, away, _between(1.4, 3))
          : _puff(from, away);
    }
  }

  void _shatter(Offset at, double radius, int pieces) {
    for (var i = 0; i < pieces; i++) {
      final way = Offset.fromDirection(
        _between(math.pi * 0.95, math.pi * 2.05),
      );
      final from = at + way * radius * _between(0.5, 1);
      _throw(from, way * _between(60, 250), _between(1.6, 4.2));
      _puff(from, way * _between(40, 200));
    }
  }

  void _topple(SnowMan man) {
    men.remove(man);
    final way = gust.dx < 0 ? -1.0 : 1.0;
    _poof(man.chest.at, 14);
    for (final (i, p) in man.parts.indexed) {
      final ball = SnowBall(at: p.at, radius: math.min(maxRadius, p.radius))
        ..angle = p.angle
        ..loose = i == 0 ? 0 : 1.2
        ..velocity = i == 0
            ? Offset.zero
            : Offset(way * (90 + 90 * i), -240 - 90.0 * i);
      balls.length < maxBalls
          ? balls.add(ball)
          : _shatter(ball.at, ball.radius, 6);
    }
  }

  Offset _heartRest(SnowHeart h, double x) {
    final r = h.radius * 1.5;
    final near = x.clamp(r, math.max(r, size.width - r)).toDouble();
    return Offset(near, groundAt(near) - h.radius * 0.8);
  }

  void _settleHeart() {
    if (piece?.heart == null) return;
    final h = heart ??= SnowHeart(Offset(size.width * heartSpot, floor));
    h
      ..held = false
      ..drop(Offset.zero)
      ..radius = SnowHeart.full
      ..at = _heartRest(h, h.at.dx);
  }

  void tell(Duration song) {
    final story = piece?.heart;
    if (story == null || size.isEmpty) return;
    final before = _told;
    _told = song;
    final news = SnowHeart.read(story, song);
    if (!news.given) {
      heart = null;
      return;
    }
    final live = song >= before && song - before < const Duration(seconds: 1);
    final gave = live && story.gives.any((g) => g > before && g <= song);
    final fresh = heart == null;
    final h = heart ??= SnowHeart(Offset(size.width * heartSpot, -30));
    if (fresh && !gave) h.at = _heartRest(h, h.at.dx);
    if (gave && !h.held) {
      final to = _nextWearer(h);
      if (h.wearer == null || to != null) {
        h.give(story.flight.inMicroseconds / 1e6, to);
      } else {
        h.wearer!.bump(3);
      }
    }
    if (news.broken && !h.broken && live) _breakHeart(h);
    h
      ..broken = news.broken
      ..stitches = news.stitches
      ..heat = news.heat
      ..frost = news.frost;
  }

  SnowMan? _nextWearer(SnowHeart h) {
    SnowMan? near;
    for (final m in men) {
      if (m.melts || m.held || identical(m, h.wearer)) continue;
      if (near == null ||
          (m.at.dx - h.at.dx).abs() < (near.at.dx - h.at.dx).abs()) {
        near = m;
      }
    }
    return near;
  }

  void _breakHeart(SnowHeart h) {
    final man = h.wearer;
    _poof(h.at, 10);
    if (h.held) return;
    if (man == null) {
      h.drop(const Offset(0, -260));
      return;
    }
    man.bump(2.4);
    final way = h.at.dx > size.width / 2 ? -1.0 : 1.0;
    h.drop(Offset(way * 170, -380));
  }

  void _stepHeart(double dt) {
    final h = heart;
    if (h == null) return;
    final man = h.wearer;
    if (man != null && (man.melts || !men.contains(man))) {
      h.drop(const Offset(0, -160));
    }
    if (h.flying) {
      _flyHeart(h, dt);
    } else if (h.wearer case final man?) {
      h.at = SnowHeart.pinOf(man);
    } else if (!h.held) {
      _dropHeart(h, dt);
    }
    h.step(dt, level);
    final rest = _heartRest(h, h.at.dx).dy;
    if (h.heat < 0.2 || h.held || h.flying) return;
    final ground = this.ground;
    if (ground != null &&
        h.wearer == null &&
        h.at.dy >= rest - 2 &&
        ground.heightAt(h.at.dx) > 4) {
      ground.take(h.at.dx, h.radius * 1.2 * h.heat);
    }
    if (_random.nextDouble() < dt * 9 * h.heat) {
      _puff(
        h.at + Offset(_between(-0.8, 0.8) * h.radius, -h.radius * 0.6),
        Offset(_between(-14, 14), _between(-150, -90)),
      );
    }
  }

  void _flyHeart(SnowHeart h, double dt) {
    h.flown += dt;
    final from = h.from!;
    var man = h.bound;
    if (man != null && (man.melts || !men.contains(man))) {
      man = h.bound = null;
    }
    final to = man == null ? _heartRest(h, from.dx) : SnowHeart.pinOf(man);
    final t = (h.flown / h.flight).clamp(0.0, 1.0);
    final falls = from.dy < 0;
    final lift = falls ? 0.0 : SnowHeart.arc * 4 * t * (1 - t);
    final sway = falls ? math.sin(t * math.pi * 4) * 16 * (1 - t) : 0.0;
    final was = h.at;
    h.at = Offset.lerp(from, to, t)! + Offset(-sway.abs(), -lift);
    h.turn += (h.at.dx - was.dx) * 0.012 + math.sin(t * math.pi * 6) * 0.01;
    if (t < 1) return;
    h.from = null;
    _poof(h.at, man == null ? 8 : 12);
    if (man != null) h.pin(man);
  }

  void _dropHeart(SnowHeart h, double dt) {
    h
      ..velocity += Offset(0, _heartGravity * dt)
      ..at += h.velocity * dt;
    if (!h.broken && h.loose <= 0) {
      for (final m in men) {
        if (m.melts) continue;
        if ((h.at - m.chest.at).distance > m.chest.radius + 4) continue;
        _poof(h.at, 10);
        h.pin(m);
        return;
      }
    }
    for (final b in balls) {
      final gap = h.at - b.at;
      final need = (h.radius + b.radius) * 0.85;
      if (b.held || gap.distance >= need) continue;
      final way = gap.dx >= 0 ? 1.0 : -1.0;
      h.at += Offset((need - gap.dx.abs()).clamp(0, 6) * way, 0);
    }
    final rest = _heartRest(h, h.at.dx);
    if (rest.dx != h.at.dx) {
      h
        ..at = Offset(rest.dx, h.at.dy)
        ..velocity = Offset(-h.velocity.dx * 0.4, h.velocity.dy);
    }
    if (h.at.dy < rest.dy) return;
    final hit = h.velocity.dy;
    if (hit > 260) _poof(rest + Offset(0, h.radius * 0.4), 6);
    h
      ..at = rest
      ..velocity = Offset(
        h.velocity.dx * math.exp(-5 * dt),
        hit > 260 ? -hit * 0.25 : 0,
      );
  }

  void _separateMen() {
    for (final (i, m) in men.indexed) {
      if (m.held || m.melts) continue;
      for (final b in balls) {
        if (b.held) continue;
        for (final p in m.parts) {
          final gap = b.at - p.at;
          final need = b.radius + p.radius;
          if (gap.distance >= need || gap.dy.abs() > need * 0.6) continue;
          final way = gap.dx >= 0 ? 1.0 : -1.0;
          b.at = b.at.translate((need - gap.dx.abs()) * way * 0.5, 0);
          if (b.velocity.dx * way < 0) {
            b.velocity = Offset(-b.velocity.dx * 0.4, b.velocity.dy);
          }
          break;
        }
      }
      for (final other in men.skip(i + 1)) {
        if (other.held || other.melts) continue;
        final gap = other.at.dx - m.at.dx;
        final need = m.parts.first.radius + other.parts.first.radius;
        if (gap.abs() >= need || (other.at.dy - m.at.dy).abs() > need) continue;
        final push = (need - gap.abs()) * (gap >= 0 ? 0.25 : -0.25);
        m.at = Offset(_inside(m, m.at.dx - push), m.at.dy);
        other.at = Offset(_inside(other, other.at.dx + push), other.at.dy);
      }
    }
  }

  void _separate() {
    for (var i = 0; i < balls.length; i++) {
      final a = balls[i];
      if (a.held) continue;
      for (var j = i + 1; j < balls.length; j++) {
        final b = balls[j];
        if (b.held) continue;
        final gap = b.at - a.at;
        final need = a.radius + b.radius;
        if (gap.distance >= need || gap.dy.abs() > need * 0.6) continue;
        final way = gap.dx >= 0 ? 1.0 : -1.0;
        final push = (need - gap.dx.abs()) / 2 * way;
        a.at = a.at.translate(-push, 0);
        b.at = b.at.translate(push, 0);
        final va = a.velocity.dx, vb = b.velocity.dx;
        if ((va - vb) * way <= 0) continue;
        a.velocity = Offset(vb * 0.7, a.velocity.dy);
        b.velocity = Offset(va * 0.7, b.velocity.dy);
      }
    }
  }

  void _smash(SnowBall ball) {
    balls.remove(ball);
    final pieces = (ball.radius / 2).round().clamp(5, 16);
    for (var i = 0; i < pieces; i++) {
      _throw(
        ball.at +
            Offset(
              _between(-ball.radius, ball.radius),
              _between(-ball.radius, ball.radius),
            ),
        Offset(-ball.velocity.dx.sign * _between(20, 260), _between(-280, 60)),
        _between(2, 5),
      );
    }
  }

  void touch(int pointer, Offset at, {bool brush = true}) {
    if (piece == null) return;
    final last = _fingers[pointer];
    final moved = last == null ? Offset.zero : at - last.$1;
    _fingers[pointer] = (at, moved * 30);
    if (!brush ||
        heart?.held == true ||
        balls.any((b) => b.held) ||
        men.any((m) => m.held)) {
      return;
    }
    for (final pile in piles) {
      if (!_touches(pile, at, 6)) continue;
      final area = pile.area!;
      final x = (at.dx - area.left) / pile.scale;
      final tall = pile.heightAt(x);
      final swept = pile.take(x, brushReach);
      if (swept < 2) continue;
      final way = moved.dx.sign;
      if (way != 0) pile.heap(x + way * brushReach * 1.7, swept * 0.4);
      final top = area.top + pile.baseAt(x) * pile.scale - 2;
      for (var k = 0; k < 5; k++) {
        final from = Offset(at.dx + _between(-brushReach, brushReach), top);
        final away = Offset(
          moved.dx * 8 + _between(-30, 30),
          _between(-90, -10),
        );
        k == 0
            ? _throw(from, away, (tall * 0.3).clamp(1.1, 3))
            : _puff(from, away);
      }
    }
  }

  void lift(int pointer) => _fingers.remove(pointer);
}
