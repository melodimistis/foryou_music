import 'dart:ui';

import 'package:flutter/material.dart';

import '../app/motion.dart';
import '../services/covers/cover_store.dart';
import 'cover_art.dart';

class CoverFlight {
  CoverFlight._(this._card);

  final _CoverTakeoffState _card;
  State<CoverLanding>? _page;

  bool get canReturn {
    final page = _page;
    if (page == null || !page.mounted) return false;
    if (!_card.mounted || !Visibility.of(_card.context)) return false;
    if (_card.widget.cover.coverKey != page.widget.cover.coverKey) return false;
    final scrolled = Scrollable.maybeOf(page.context)?.position.pixels ?? 0;
    return scrolled < page.widget.cover.size / 2;
  }

  static Future<void> open(
    BuildContext context,
    CoverFlight? flight,
    WidgetBuilder page,
  ) {
    flight?._card.prepare();
    return pushMotion(context, ScreenMotion.detail, page);
  }

  Widget _carry(CoverArt cover) => Hero(
    tag: this,
    curve: Curves.easeOutCubic,
    createRectTween: (from, to) =>
        MaterialRectCenterArcTween(begin: from, end: to),
    flightShuttleBuilder: _inFlight,
    child: cover,
  );

  static CoverArt _coverOf(BuildContext hero) =>
      (hero.widget as Hero).child as CoverArt;

  static Widget _inFlight(
    BuildContext context,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext from,
    BuildContext to,
  ) {
    final opening = direction == HeroFlightDirection.push;
    final card = _coverOf(opening ? from : to);
    final page = _coverOf(opening ? to : from);
    final sharpest = page.size > card.size ? page : card;
    final layers = CoverStore.fileFor(sharpest.coverKey) == null
        ? [sharpest]
        : [sharpest == page ? card : page, sharpest];
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) => ClipRRect(
        borderRadius: BorderRadius.circular(
          lerpDouble(card.radius, page.radius, animation.value)!,
        ),
        child: child,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final cover in layers)
            FittedBox(
              child: CoverArt(
                coverKey: cover.coverKey,
                size: cover.size,
                radius: 0,
              ),
            ),
        ],
      ),
    );
  }
}

typedef TakeoffBuilder =
    Widget Function(BuildContext context, CoverFlight flight, Widget cover);

class CoverTakeoff extends StatefulWidget {
  const CoverTakeoff({super.key, required this.cover, required this.builder});

  final CoverArt cover;
  final TakeoffBuilder builder;

  @override
  State<CoverTakeoff> createState() => _CoverTakeoffState();
}

class _CoverTakeoffState extends State<CoverTakeoff> {
  late final _flight = CoverFlight._(this);
  bool _ready = false;

  void prepare() {
    if (mounted && !_ready) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    final cover = widget.cover;
    return widget.builder(
      context,
      _flight,
      _ready ? _flight._carry(cover) : cover,
    );
  }
}

class CoverLanding extends StatefulWidget {
  const CoverLanding({super.key, required this.flight, required this.cover});

  final CoverFlight? flight;
  final CoverArt cover;

  @override
  State<CoverLanding> createState() => _CoverLandingState();
}

class _CoverLandingState extends State<CoverLanding> {
  @override
  void initState() {
    super.initState();
    widget.flight?._page = this;
  }

  @override
  void dispose() {
    if (widget.flight?._page == this) widget.flight?._page = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final flight = widget.flight;
    if (flight == null) return widget.cover;
    return _WayBack(flight: flight, child: flight._carry(widget.cover));
  }
}

class _WayBack extends HeroMode {
  const _WayBack({required this.flight, required super.child});

  final CoverFlight flight;

  @override
  bool get enabled => flight.canReturn;
}
