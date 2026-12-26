import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/motion.dart';
import 'cover_gradient.dart';
import 'cover_palette.dart';
import 'fluid_clock.dart';
import 'fluid_tones.dart';

class CoverFluid extends StatefulWidget {
  const CoverFluid({
    super.key,
    required this.palette,
    this.quiet,
    this.start,
    this.child,
  });

  static const asset = 'shaders/cover_fluid.frag';
  static const melt = 1.4;

  final CoverPalette palette;
  final GlobalKey? quiet;
  final double? start;
  final Widget? child;

  static ui.FragmentProgram? _program;
  static Future<void>? _loading;
  static bool _broken = false;
  static double? _left;

  static bool get ready => _program != null;

  static Future<void> prepare([String from = asset]) => _loading ??= () async {
    try {
      _program = await ui.FragmentProgram.fromAsset(from);
    } catch (e) {
      _broken = true;
      debugPrint('Fluid cover shader is not available: $e');
    }
  }();

  @visibleForTesting
  static void forget() {
    _program = null;
    _loading = null;
    _broken = false;
    _left = null;
  }

  @override
  State<CoverFluid> createState() => _CoverFluidState();
}

class _CoverFluidState extends State<CoverFluid> {
  late final _clock = FluidClock(
    seconds: widget.start ?? CoverFluid._left ?? Random().nextDouble() * 36000,
  );
  late final _look = FluidLook.rising(FluidTones.of(widget.palette));
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _clock.addListener(_flow);
    if (!CoverFluid.ready && !CoverFluid._broken) {
      CoverFluid.prepare().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _clock.running = !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
  }

  @override
  void didUpdateWidget(CoverFluid old) {
    super.didUpdateWidget(old);
    if (old.palette != widget.palette) {
      _look.turnTo(FluidTones.of(widget.palette));
    }
  }

  @override
  void dispose() {
    CoverFluid._left = _clock.seconds;
    _clock.dispose();
    _shader?.dispose();
    super.dispose();
  }

  void _flow() => _look.flow(_clock.step, _quietRect());

  Rect? _quietRect() {
    final own = context.findRenderObject();
    final text = widget.quiet?.currentContext?.findRenderObject();
    if (own is! RenderBox || text is! RenderBox) return null;
    if (!own.hasSize || !text.hasSize || text.size.isEmpty) return null;
    return text.localToGlobal(Offset.zero, ancestor: own) & text.size;
  }

  Widget _backdrop(BuildContext context) {
    if (CoverFluid._broken) {
      return AnimatedSwitcher(
        transitionBuilder: fadeSwitch,
        duration: const Duration(milliseconds: 900),
        child: CoverGradient(
          key: ValueKey(widget.palette),
          palette: widget.palette,
        ),
      );
    }
    final program = CoverFluid._program;
    if (program == null) return ColoredBox(color: _look.tones.ink);
    return RepaintBoundary(
      child: CustomPaint(
        willChange: _clock.running,
        painter: FluidPainter(
          shader: _shader ??= program.fragmentShader(),
          clock: _clock,
          look: _look,
          quiet: _quietRect,
          pixels: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      fit: StackFit.expand,
      children: [_backdrop(context), ?widget.child],
    );
  }
}

class FluidLook {
  FluidLook(this._to) : _from = _to, _turn = 1;

  FluidLook.rising(this._to)
    : _from = FluidTones(ink: _to.ink, rim: _to.ink, glow: _to.ink),
      _turn = 0;

  FluidTones _from;
  FluidTones _to;
  double _turn;
  Rect? quiet;

  FluidTones get tones => _turn >= 1
      ? _to
      : FluidTones.lerp(_from, _to, Curves.easeInOut.transform(_turn));

  void turnTo(FluidTones next) {
    if (next == _to) return;
    _from = tones;
    _to = next;
    _turn = 0;
  }

  void flow(double step, Rect? target) {
    _turn = min(1, _turn + step / CoverFluid.melt);
    if (target == null) return;
    quiet = Rect.lerp(quiet ?? target, target, 1 - exp(-step * 5));
  }

  void settle(Rect? target) {
    _turn = 1;
    quiet = target;
  }
}

class FluidPainter extends CustomPainter {
  FluidPainter({
    required this.shader,
    required this.clock,
    required this.look,
    required this.quiet,
    required this.pixels,
  }) : super(repaint: clock);

  static const nowhere = Rect.fromLTRB(-9999, -9999, -9999, -9999);

  final ui.FragmentShader shader;
  final FluidClock clock;
  final FluidLook look;
  final Rect? Function() quiet;
  final double pixels;

  static double grainOf(double pixels) =>
      pixels / max(1, (pixels / 1.6).round());

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (!clock.running) look.settle(quiet());
    look.quiet ??= quiet();
    final calm = look.quiet ?? nowhere;
    final tones = look.tones;
    final values = [
      size.width,
      size.height,
      for (var i = 0; i < 12; i++) FluidClock.phaseOf(i, clock.seconds),
      calm.left,
      calm.top,
      calm.right,
      calm.bottom,
      for (final c in [tones.ink, tones.rim, tones.glow]) ...[c.r, c.g, c.b],
      grainOf(pixels),
    ];
    for (final (i, v) in values.indexed) {
      shader.setFloat(i, v);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    clock.painted();
  }

  @override
  bool shouldRepaint(FluidPainter old) =>
      !clock.running || old.pixels != pixels || old.shader != shader;
}
