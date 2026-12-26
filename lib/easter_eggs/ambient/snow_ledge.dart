import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../easter_egg_controller.dart';
import '../easter_egg_layer.dart';
import '../egg_entry.dart';
import 'snow_field.dart';
import 'snow_ink.dart';
import 'snow_pile.dart';
import 'snow_words.dart';

class SnowScope extends InheritedWidget {
  const SnowScope({super.key, required this.field, required super.child});

  final SnowField field;

  static SnowField? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SnowScope>()?.field;

  @override
  bool updateShouldNotify(SnowScope oldWidget) => oldWidget.field != field;
}

class SnowLedge extends StatefulWidget {
  const SnowLedge({super.key, required this.child, this.radius = 12})
    : lay = SnowLay.cap,
      limit = 14,
      words = null,
      style = null;

  const SnowLedge.card({super.key, required this.child, this.radius = 10})
    : lay = SnowLay.cap,
      limit = 11,
      words = null,
      style = null;

  const SnowLedge.small({super.key, required this.child, this.radius = 8})
    : lay = SnowLay.cap,
      limit = 8,
      words = null,
      style = null;

  const SnowLedge.word({
    super.key,
    required this.child,
    required List<SnowWord> Function() this.words,
    required TextStyle this.style,
  }) : lay = SnowLay.word,
       radius = 0,
       limit = 6.6;

  static const dimmed = 0.55;
  static const room = 16.0;

  static void warm(
    BuildContext context,
    Iterable<String> words,
    TextStyle style,
  ) {
    final snows = context.select<EasterEggController?, bool>(
      (c) => c?.show?.snow != null,
    );
    if (!snows) return;
    WordTops.warm(
      words,
      DefaultTextStyle.of(context).style.merge(style),
      MediaQuery.textScalerOf(context),
    );
  }

  final Widget child;
  final double radius;
  final double limit;
  final SnowLay lay;
  final List<SnowWord> Function()? words;
  final TextStyle? style;

  @override
  State<SnowLedge> createState() => _SnowLedgeState();
}

class _SnowLedgeState extends State<SnowLedge> {
  SnowField? _field;
  SnowPile? _pile;
  ModalRoute<Object?>? _route;
  bool _onStage = true;
  WordTops? _tops;
  Object? _topsKey;
  bool _waiting = false;

  bool get _isWord => widget.lay == SnowLay.word;

  Rect? _locate() {
    if (!mounted || !_onStage || _route?.isCurrent == false) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final size = box.size;
    if (size.width < 4) return null;
    final side = WordTops.pad.toDouble();
    if (!_isWord) _pile?.rest(size.width, radius: widget.radius);
    return MatrixUtils.transformRect(
      box.getTransformTo(null),
      _isWord
          ? Rect.fromLTWH(-side, 0, size.width + side * 2, 1)
          : Rect.fromLTWH(0, 0, size.width, 1),
    );
  }

  void _follow(SnowPiece? piece, SnowField? field) {
    if (piece == null || field == null) {
      final old = _pile;
      if (old != null) _field?.detach(old);
      _pile = null;
      _field = null;
      _wait(false);
      return;
    }
    if (_pile != null && identical(field, _field)) return;
    _field = field;
    _tops = null;
    _topsKey = null;
    final pile = _pile = SnowPile(
      lay: widget.lay,
      limit: widget.limit,
      seed: identityHashCode(this) % 97,
      locate: _locate,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(_pile, pile)) return;
      _locate();
      field.attach(pile);
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        pile.fill(0.7);
      }
    });
  }

  void _onTops() {
    if (mounted) setState(() {});
  }

  void _wait(bool on) {
    if (on == _waiting) return;
    _waiting = on;
    on
        ? WordTops.ready.addListener(_onTops)
        : WordTops.ready.removeListener(_onTops);
  }

  List<SnowWord> _readWords(SnowPile pile) {
    final words = widget.words!();
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    final scaler = MediaQuery.textScalerOf(context);
    final key = (words.map((w) => w.text).join('|'), style, scaler);
    if (key != _topsKey) {
      final tops = WordTops.joined(words, style, scaler);
      _wait(tops == null);
      if (tops != null) {
        pile.restOn(tops.size.width, tops.size.height, tops.tops);
        _tops = tops;
        _topsKey = key;
      }
    }
    var glow = 0.0;
    for (final w in words) {
      glow += SnowPilePainter.lightOf(w.progress) / words.length;
    }
    pile.glow = glow;
    return words;
  }

  @override
  void dispose() {
    _wait(false);
    final pile = _pile;
    if (pile != null) _field?.detach(pile);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final piece = context.select<EasterEggController?, SnowPiece?>(
      (c) => c?.show?.snow,
    );
    _follow(piece, SnowScope.of(context));
    final pile = _pile;
    if (pile != null) {
      _route = ModalRoute.of(context);
      _onStage = Visibility.of(context);
    }
    final Widget snow = pile == null
        ? const SizedBox.shrink()
        : CustomPaint(
            key: ObjectKey(pile),
            size: Size.infinite,
            painter: SnowPilePainter(
              pile: pile,
              piece: piece!,
              words: _isWord ? _readWords(pile) : const [],
              tops: _tops,
            ),
          );
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        widget.child,
        if (_isWord) ...[
          if (pile != null) Positioned.fill(child: IgnorePointer(child: snow)),
        ] else
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: EasterEggLayer.fade,
                transitionBuilder: fadeSwitch,
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [...previous, ?current],
                ),
                child: pile == null
                    ? const SizedBox.shrink()
                    : RepaintBoundary(key: ObjectKey(pile), child: snow),
              ),
            ),
          ),
      ],
    );
  }
}

class SnowPilePainter extends CustomPainter {
  SnowPilePainter({
    required this.pile,
    required this.piece,
    this.words = const [],
    this.tops,
  }) : super(repaint: pile);

  static const _blend = 7.0;

  final SnowPile pile;
  final SnowPiece piece;
  final List<SnowWord> words;
  final WordTops? tops;

  static double lightOf(double progress) =>
      SnowLedge.dimmed +
      (1 - SnowLedge.dimmed) *
          Curves.easeOut.transform((progress * 2.5).clamp(0.0, 1.0));

  static double across(
    double x,
    List<double> ends,
    double Function(int part) of,
  ) {
    var value = of(0);
    for (var k = 0; k + 1 < ends.length; k++) {
      final t = ((x - ends[k]) / _blend + 0.5).clamp(0.0, 1.0);
      if (t <= 0) break;
      value += (of(k + 1) - value) * t;
    }
    return value;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (pile.count == 0 || pile.tallest < 0.4) return;
    final ink = SnowInk.of(piece);
    if (pile.lay == SnowLay.cap) {
      ink.drift(
        canvas,
        runs: pile.runs,
        step: pile.step,
        under: (i) => pile.base[i],
        tall: pile.height,
        shadow: 0.2,
        reach: 5,
        depth: 12,
      );
      return;
    }
    final ends = tops?.ends ?? const <double>[];
    if (words.isEmpty || ends.length != words.length) return;
    final shifts = Float32List(pile.count), lights = Float32List(pile.count);
    for (var i = 0; i < pile.count; i++) {
      final x = (i + 0.5) * pile.step;
      shifts[i] = across(x, ends, (k) => words[k].shift);
      lights[i] = across(x, ends, (k) => lightOf(words[k].progress));
    }
    ink.drift(
      canvas,
      runs: pile.runs,
      step: pile.step,
      left: -WordTops.pad.toDouble(),
      under: (i) => pile.base[i] + shifts[i],
      tall: pile.height,
      light: (i) => lights[i],
      soft: 0.8,
      blunt: 5,
      shadow: 0.34,
      reach: 2.6,
      depth: 6,
    );
  }

  @override
  bool shouldRepaint(SnowPilePainter oldDelegate) =>
      words.isNotEmpty ||
      oldDelegate.pile != pile ||
      oldDelegate.piece != piece ||
      oldDelegate.tops != tops;
}
