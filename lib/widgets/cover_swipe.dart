import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../models/song.dart';
import '../providers/player_controller.dart';
import '../services/covers/blurred_cover.dart';
import 'cover_art.dart';
import 'player_morph.dart';

class CoverSwipe extends StatefulWidget {
  const CoverSwipe({
    super.key,
    required this.busy,
    required this.child,
    this.pane = false,
  });

  static const gap = 40.0;
  static const share = 0.3;
  static const firm = 0.5;
  static const give = 0.55;
  static const reach = 2;
  static const answerIn = Duration(milliseconds: 700);

  final ValueNotifier<bool> busy;
  final Widget child;
  final bool pane;

  static double sizeIn(BoxConstraints c) =>
      math.max(math.min(c.maxWidth, c.maxHeight - 16), 0);

  @override
  State<CoverSwipe> createState() => CoverSwipeState();
}

class CoverSwipeState extends State<CoverSwipe>
    with SingleTickerProviderStateMixin {
  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 300,
    ratio: 1,
  );

  late final AnimationController _x;
  final _trail = <int, Song>{};
  PlayerMorphState? _morph;
  Object? _warmed;
  double _size = 0;
  double _span = 1;
  double _origin = 0;
  double _moved = 0;
  bool _held = false;
  int _asked = 0;
  Song? _leaving;
  Timer? _late;
  PlayerController? _asking;

  double get offset => _x.value;

  PlayerController get _player => context.read<PlayerController>();

  @override
  void initState() {
    super.initState();
    _x = AnimationController.unbounded(vsync: this)
      ..addStatusListener(_onStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final morph = PlayerMorph.maybeOf(context);
    if (morph == _morph) return;
    _morph?.settled.removeListener(_warm);
    _morph = morph?..settled.addListener(_warm);
  }

  @override
  void dispose() {
    _morph?.settled.removeListener(_warm);
    _stopAsking();
    _x.dispose();
    super.dispose();
  }

  void _warm() {
    final morph = _morph;
    if (!mounted || _size <= 0) return;
    if (morph != null && !morph.settled.value) return;
    PillCover.remember(context, _size);
    final player = _player;
    for (final song in [player.nextSong, player.previousSong, player.current]) {
      if (song == null) continue;
      unawaited(BlurredCover.of(song.coverKey));
      final image = CoverArt.imageOf(context, song.coverKey, _size);
      if (image == null) continue;
      unawaited(precacheImage(image, context, onError: (_, _) {}));
    }
  }

  void _setBusy(bool on) {
    if (widget.busy.value == on) return;
    setState(() => widget.busy.value = on);
  }

  void _rest() {
    _trail.clear();
    _setBusy(false);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_held && _asked == 0) _rest();
  }

  double _band(double distance) {
    final room = _span * CoverSwipe.firm;
    return room * (1 - 1 / (distance * CoverSwipe.give / room + 1));
  }

  double _follow(double moved) {
    final to = _origin + moved;
    if (to > 0 && _player.previousSong == null) {
      final edge = math.max(_origin, 0.0);
      return to <= edge ? to : edge + _band(to - edge);
    }
    if (to < 0 && _player.nextSong == null) {
      final edge = math.min(_origin, 0.0);
      return to >= edge ? to : edge - _band(edge - to);
    }
    return to.clamp(-_span, _span);
  }

  void _down(DragDownDetails _) {
    if (_x.isAnimating) _x.stop();
  }

  void _start(DragStartDetails _) {
    _x.stop();
    _held = true;
    _origin = _x.value;
    _moved = 0;
    _setBusy(true);
  }

  void _move(DragUpdateDetails d) {
    if (!_held) return;
    _moved += d.delta.dx;
    _x.value = _follow(_moved);
  }

  int _sideFor(double speed) {
    if (speed.abs() >= PlayerMotion.flick) {
      final way = speed < 0 ? -1 : 1;
      return _moved * way >= 0 || _x.value * way >= 0 ? way : 0;
    }
    final need = _span * CoverSwipe.share;
    return _moved <= -need
        ? -1
        : _moved >= need
        ? 1
        : 0;
  }

  void _end(DragEndDetails d) {
    if (!_held) return;
    _held = false;
    final speed = d.primaryVelocity ?? 0;
    final side = _sideFor(speed);
    final player = _player;
    final to = side < 0
        ? player.nextSong
        : side > 0
        ? player.previousSong
        : null;
    if (to != null && player.remote) return _ask(side, speed);
    if (to != null) _turn(side);
    final x = _x.value;
    final open = x < 0 ? player.nextSong : player.previousSong;
    _settle(to != null || open != null ? speed : speed * CoverSwipe.give / 2);
  }

  void _cancel() {
    _held = false;
    if (!_x.isAnimating) _settle(0, _asked * _span);
  }

  void _ask(int side, double speed) {
    _stopAsking();
    final player = _player;
    _asked = side;
    _leaving = player.current;
    _asking = player..addListener(_onAnswer);
    _late = Timer(CoverSwipe.answerIn, () {
      _stopAsking();
      if (!_held) _settle(0);
    });
    _settle(speed, side * _span);
    unawaited(side < 0 ? player.next() : player.skipBack());
  }

  void _stopAsking() {
    _late?.cancel();
    _asking?.removeListener(_onAnswer);
    _late = null;
    _asking = null;
    _leaving = null;
    _asked = 0;
  }

  void _onAnswer() {
    final from = _leaving;
    final side = _asked;
    if (side == 0 || _asking?.current == from) return;
    _stopAsking();
    final speed = _x.isAnimating ? _x.velocity : 0.0;
    _shift(side, from);
    if (!_held) _settle(speed);
  }

  void _turn(int side) {
    final player = _player;
    _shift(side, player.current);
    unawaited(side < 0 ? player.next() : player.skipBack());
  }

  void _shift(int side, Song? from) {
    final passed = {
      for (final MapEntry(:key, :value) in _trail.entries)
        if ((key + side).abs() <= CoverSwipe.reach) key + side: value,
      side: ?from,
    };
    _trail
      ..clear()
      ..addAll(passed);
    _x.value -= side * _span;
    if (_held) _origin -= side * _span;
  }

  void _settle(double speed, [double to = 0]) {
    final x = _x.value;
    if (x == to || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _x.value = to;
      if (_asked == 0) _rest();
      return;
    }
    _x.animateWith(
      SpringSimulation(
        _spring,
        x,
        to,
        PlayerMotion.calm(_spring, x - to, speed),
        snapToEnd: true,
        tolerance: const Tolerance(distance: 0.4, velocity: 10),
      ),
    );
  }

  Widget _slide(int slot, Widget child, {Key? key}) =>
      _Slide(key: key, x: _x, from: slot * _span, child: child);

  @override
  Widget build(BuildContext context) {
    final (before, after, _) = context
        .select<PlayerController, (Song?, Song?, int)>(
          (p) => (p.previousSong, p.nextSong, p.revision),
        );
    final busy = widget.busy.value;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      supportedDevices: PlayerMotion.fingers,
      excludeFromSemantics: true,
      onHorizontalDragDown: _down,
      onHorizontalDragStart: _start,
      onHorizontalDragUpdate: _move,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: _cancel,
      child: LayoutBuilder(
        builder: (context, c) {
          final size = CoverSwipe.sizeIn(c);
          _size = size;
          _span = c.maxWidth + CoverSwipe.gap;
          final seen = (size, before?.coverKey, after?.coverKey);
          if (seen != _warmed) {
            _warmed = seen;
            WidgetsBinding.instance.addPostFrameCallback((_) => _warm());
          }
          return _SoftEdge(
            on: busy && widget.pane,
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                if (busy)
                  for (final MapEntry(key: slot, value: song) in {
                    -1: before,
                    1: after,
                    ..._trail,
                  }.entries)
                    if (song != null)
                      _slide(
                        slot,
                        key: ValueKey((slot, song.id)),
                        Center(
                          child: FramedCover(
                            cover: CoverArt(
                              coverKey: song.coverKey,
                              size: size,
                              radius: FramedCover.radius,
                            ),
                          ),
                        ),
                      ),
                _slide(0, key: const ValueKey('current'), widget.child),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SoftEdge extends SingleChildRenderObjectWidget {
  const _SoftEdge({required this.on, required super.child});

  final bool on;

  @override
  RenderSoftEdge createRenderObject(BuildContext context) => RenderSoftEdge(on);

  @override
  void updateRenderObject(BuildContext context, RenderSoftEdge edge) =>
      edge.on = on;
}

class RenderSoftEdge extends RenderProxyBox {
  RenderSoftEdge(this._on);

  static const _around = 200.0;
  static const _past = 30.0;

  final _clip = LayerHandle<ClipRectLayer>();
  bool _on;

  set on(bool value) {
    if (value == _on) return;
    _on = value;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => _on && child != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_on) {
      _clip.layer = null;
      layer = null;
      super.paint(context, offset);
      return;
    }
    final area = Rect.fromLTRB(
      -_around,
      -_around,
      size.width + _past,
      size.height + _around,
    );
    final mask = (layer as ShaderMaskLayer?) ?? ShaderMaskLayer();
    mask
      ..shader = LinearGradient(
        colors: const [Colors.white, Colors.white, Color(0x00FFFFFF)],
        stops: [0, 1 - _past / area.width, 1],
      ).createShader(Offset.zero & area.size)
      ..maskRect = area.shift(offset)
      ..blendMode = BlendMode.dstIn;
    layer = mask;
    _clip.layer = context.pushClipRect(
      needsCompositing,
      offset,
      area,
      (context, offset) => context.pushLayer(mask, super.paint, offset),
      oldLayer: _clip.layer,
    );
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}

class _Slide extends StatelessWidget {
  const _Slide({
    super.key,
    required this.x,
    required this.from,
    required this.child,
  });

  final Animation<double> x;
  final double from;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: x,
    builder: (context, child) =>
        Transform.translate(offset: Offset(x.value + from, 0), child: child),
    child: RepaintBoundary(child: child),
  );
}
