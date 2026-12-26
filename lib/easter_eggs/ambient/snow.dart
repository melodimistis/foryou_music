import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../egg_entry.dart';
import '../egg_ticker.dart';
import 'pulse.dart';
import 'snow_field.dart';
import 'snow_heart.dart';
import 'snow_ink.dart';
import 'snow_man.dart';
import 'snow_pile.dart';
import 'snow_words.dart';

class PhoneShake {
  PhoneShake._();

  static const channelName = 'foryou/shake';
  static const _channel = EventChannel(channelName);

  static Stream<Offset>? get stream => Platform.isAndroid
      ? _channel.receiveBroadcastStream().map(read).where((o) => o.isFinite)
      : null;

  static Offset read(Object? event) => switch (event) {
    [final num x, final num y] => Offset(x.toDouble(), y.toDouble()),
    _ => Offset.zero,
  };
}

class SnowDragRecognizer extends PanGestureRecognizer {
  SnowDragRecognizer({super.debugOwner});

  static const slop = 8.0;

  static double slopOf(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.mouse ? kPrecisePointerHitSlop : slop;

  SnowGrab? Function(Offset at)? probe;
  SnowGrab? found;
  final _starts = <int, Offset>{};

  @override
  bool isPointerAllowed(PointerEvent event) {
    if (_starts.isNotEmpty || !super.isPointerAllowed(event)) return false;
    final hit = probe?.call(event.localPosition);
    if (hit == null) return false;
    found = hit;
    return true;
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _starts[event.pointer] = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    final start = _starts[event.pointer];
    final grab = found;
    if (start != null &&
        event is PointerMoveEvent &&
        grab is GrabSnow &&
        grab.sideways) {
      final moved = event.position - start;
      if (moved.distance > slopOf(event.kind) &&
          moved.dy.abs() > moved.dx.abs()) {
        _starts[event.pointer] = Offset.infinite;
        resolvePointer(event.pointer, GestureDisposition.rejected);
        return;
      }
    }
    super.handleEvent(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _starts.clear();
    super.didStopTrackingLastPointer(pointer);
  }

  @override
  void rejectGesture(int pointer) {
    _starts.remove(pointer);
    super.rejectGesture(pointer);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) => globalDistanceMoved.abs() > slopOf(pointerDeviceKind);

  @override
  String get debugDescription => 'snow drag';
}

class SnowOverlay extends StatefulWidget {
  const SnowOverlay({
    super.key,
    required this.piece,
    required this.field,
    this.level,
    this.still = false,
    this.shakes,
  });

  final SnowPiece piece;
  final SnowField field;
  final ValueListenable<double>? level;
  final bool still;
  final Stream<Offset>? shakes;

  @override
  State<SnowOverlay> createState() => SnowOverlayState();
}

class SnowOverlayState extends EggAnimatedState<SnowOverlay>
    with EggSongTime<SnowOverlay> {
  static const scanEvery = 3;
  static const readEvery = 10;

  StreamSubscription<Offset>? _shakes;
  Duration _before = Duration.zero;
  int _tick = 0;
  SnowToy? _held;

  SnowField get _field => widget.field;

  @override
  bool get still => widget.still;

  @override
  void initState() {
    _field.begin(widget.piece);
    super.initState();
  }

  @override
  void sync() {
    super.sync();
    _field.moving = running;
    if (running) {
      _shakes ??= (widget.shakes ?? PhoneShake.stream)?.listen(
        _field.jolt,
        onError: (Object _) {},
      );
    } else {
      _shakes?.cancel();
      _shakes = null;
    }
  }

  @override
  void didUpdateWidget(SnowOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.still == widget.still) return;
    if (widget.still) _field.settle();
    sync();
  }

  @override
  void dispose() {
    _shakes?.cancel();
    if (identical(_field.piece, widget.piece)) _field.end();
    super.dispose();
  }

  static double paceAt(SnowPiece piece, Duration song) {
    for (final (from, until, pace) in piece.paces) {
      if (song >= from && song < until) return pace;
    }
    return 1;
  }

  static double knockBetween(SnowPiece piece, Duration from, Duration to) {
    if (to <= from || to - from > const Duration(seconds: 1)) return 0;
    var share = 0.0;
    for (final (at, strength) in piece.knocks) {
      if (at > from && at <= to) share = math.max(share, strength);
    }
    return share;
  }

  @override
  void advance(double seconds) {
    if (!identical(_field.piece, widget.piece)) return;
    tickSong(seconds);
    final wanted = paceAt(widget.piece, song);
    _field
      ..tell(song)
      ..level = widget.level?.value ?? 1
      ..pace += (wanted - _field.pace) * math.min(1, seconds * 5);
    final scan = _tick++ % scanEvery == 0;
    if (_tick % readEvery == 0) WordTops.next();
    var origin = Offset.zero;
    if (scan) {
      final box = context.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) {
        origin = box.localToGlobal(Offset.zero);
      }
    }
    _field.step(seconds, origin: origin, scan: scan);
    final knock = knockBetween(widget.piece, _before, song);
    if (knock > 0) _field.knock(knock);
    _before = song;
  }

  void _start(DragStartDetails d, SnowDragRecognizer drag) {
    final found = drag.found;
    if (found == null) return;
    _held = _field.grab(found, d.localPosition);
  }

  void _drop(Offset velocity) {
    final toy = _held;
    _held = null;
    if (toy != null) _field.release(toy, velocity);
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.maybeViewPaddingOf(context) ?? EdgeInsets.zero;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final fresh = _field.ground == null;
        _field.layout(size, size.height - padding.bottom);
        if (widget.still && fresh) _field.settle();
        final painted = RepaintBoundary(
          child: CustomPaint(
            size: size,
            painter: SnowPainter(
              field: _field,
              piece: widget.piece,
              repaint: frames,
            ),
          ),
        );
        if (widget.still) return IgnorePointer(child: painted);
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (e) =>
              _field.touch(e.pointer, e.localPosition, brush: false),
          onPointerMove: (e) => _field.touch(e.pointer, e.localPosition),
          onPointerHover: (e) =>
              _field.touch(-1, e.localPosition, brush: false),
          onPointerUp: (e) => _field.lift(e.pointer),
          onPointerCancel: (e) => _field.lift(e.pointer),
          child: RawGestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            gestures: {
              SnowDragRecognizer:
                  GestureRecognizerFactoryWithHandlers<SnowDragRecognizer>(
                    () => SnowDragRecognizer(debugOwner: this),
                    (drag) => drag
                      ..probe = _field.probe
                      ..dragStartBehavior = DragStartBehavior.down
                      ..onStart = ((d) => _start(d, drag))
                      ..onUpdate = (d) {
                        final toy = _held;
                        if (toy != null) _field.drag(toy, d.localPosition);
                      }
                      ..onEnd = ((d) => _drop(d.velocity.pixelsPerSecond))
                      ..onCancel = () => _drop(Offset.zero),
                  ),
            },
            child: IgnorePointer(child: painted),
          ),
        );
      },
    );
  }
}

class SnowPainter extends CustomPainter {
  SnowPainter({required this.field, required this.piece, super.repaint})
    : _ink = SnowInk.of(piece),
      _men = SnowManInk(piece),
      _heart = switch (piece.heart) {
        final story? => SnowHeartInk(piece, story),
        null => null,
      };

  final SnowField field;
  final SnowPiece piece;
  final SnowInk _ink;
  final SnowManInk _men;
  final SnowHeartInk? _heart;

  static const lumpy = 2.4;
  static const _flakeSizes = [2.4, 3.6, 5.0];
  static const _flakeLights = [0.55, 0.75, 0.9];

  @override
  void paint(Canvas canvas, Size size) {
    if (!identical(field.piece, piece)) return;
    _paintFlakes(canvas);
    final beat = field.time * piece.bpm / 60 * math.pi;
    for (final m in field.men) {
      _men.stand(canvas, m, beat, field.floor);
    }
    for (final b in field.balls) {
      _ink.ball(canvas, b.at, b.radius, b.angle);
    }
    _paintHeart(canvas, beat);
    _paintGround(canvas, size);
    final rest = SnowRest(
      width: size.width,
      floor: field.floor,
      surface: field.surfaceAt,
    );
    for (final m in field.men) {
      _men.lie(canvas, m, beat, rest);
    }
    _paintLoose(canvas);
  }

  void _paintHeart(Canvas canvas, double beat) {
    final heart = field.heart, ink = _heart;
    if (heart == null || ink == null) return;
    final man = heart.wearer;
    canvas.save();
    if (man != null) _men.pose(canvas, man, beat);
    ink.draw(canvas, heart, beat / math.pi);
    canvas.restore();
  }

  void _paintFlakes(Canvas canvas) {
    final rows = [<Offset>[], <Offset>[], <Offset>[]];
    for (final f in field.flakes) {
      if (!f.alive) continue;
      rows[f.depth < 0.63 ? 0 : (f.depth < 0.82 ? 1 : 2)].add(f.at);
    }
    for (final (i, row) in rows.indexed) {
      _ink.dots(canvas, row, _flakeSizes[i], _flakeLights[i]);
    }
  }

  void _paintLoose(Canvas canvas) {
    for (final slide in field.slides) {
      canvas
        ..save()
        ..translate(slide.at.dx + slide.shift.dx, slide.at.dy + slide.shift.dy)
        ..scale(slide.scale);
      _ink.drift(
        canvas,
        runs: slide.runs,
        step: slide.step,
        under: (i) => slide.base[i] + slide.fallAt(i),
        tall: slide.tallAt,
        light: slide.lightAt,
      );
      canvas.restore();
    }
    final rows = [<Offset>[], <Offset>[], <Offset>[]];
    for (final f in field.puffs) {
      rows[(f.left * 3).floor().clamp(0, 2)].add(f.at);
    }
    _ink
      ..dots(canvas, rows[0], 2, 0.25)
      ..dots(canvas, rows[1], 2.5, 0.5)
      ..dots(canvas, rows[2], 2.9, 0.78);
    final small = [
      for (final c in field.clumps)
        if (c.radius < lumpy) c,
    ];
    _ink.dots(
      canvas,
      [for (final c in small) c.at],
      1.7,
      0.94,
      sizes: [for (final c in small) c.radius],
    );
    for (final c in field.clumps) {
      if (c.radius < lumpy) continue;
      _ink.ball(canvas, c.at, c.radius, c.radius * 9, rough: 4);
    }
  }

  void _paintGround(Canvas canvas, Size size) {
    final ground = field.ground;
    if (ground == null || ground.tallest < 0.3) return;
    _ink.drift(
      canvas,
      runs: ground.runs,
      step: ground.step,
      under: (_) => field.floor,
      tall: ground.height,
      soft: 1.3,
      depth: double.infinity,
      blunt: 0,
    );
    final below = Rect.fromLTRB(0, field.floor, size.width, size.height);
    if (below.height < 1) return;
    canvas.drawRect(
      below,
      Paint()
        ..shader = ui.Gradient.linear(below.topCenter, below.bottomCenter, [
          piece.color.withValues(alpha: SnowPile.ease(ground.tallest / 4)),
          piece.color.withValues(alpha: 0),
        ]),
    );
  }

  @override
  bool shouldRepaint(SnowPainter oldDelegate) =>
      oldDelegate.field != field || oldDelegate.piece != piece;
}
