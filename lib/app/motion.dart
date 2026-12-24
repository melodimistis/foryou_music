import 'package:flutter/material.dart';

enum ScreenMotion { detail, info, settings, yoru, room, player, fadeThrough }

class MotionSpec {
  const MotionSpec({
    required this.duration,
    required this.reverseDuration,
    required this.enter,
    required this.covered,
  });

  final Duration duration;
  final Duration reverseDuration;
  final Widget Function(Eased animation, Widget child) enter;
  final Widget Function(Eased secondary, Widget child) covered;
}

class Eased {
  Eased(this.parent);

  final Animation<double> parent;
  final _made = <(Curve, Curve), CurvedAnimation>{};

  Animation<double> by([
    Curve curve = Curves.easeOutCubic,
    Curve reverse = Curves.easeInCubic,
  ]) => _made[(curve, reverse)] ??= CurvedAnimation(
    parent: parent,
    curve: curve,
    reverseCurve: reverse,
  );

  void dispose() {
    for (final curve in _made.values) {
      curve.dispose();
    }
    _made.clear();
  }
}

Widget fadeSwitch(Widget child, Animation<double> animation) =>
    FadeTransition(opacity: animation, child: child);

Widget _dim(Eased secondary, Widget child, {double to = 0.6}) => FadeTransition(
  opacity: Tween(begin: 1.0, end: to).animate(secondary.by()),
  child: child,
);

Widget _shrink(Eased secondary, Widget child, double to) => ScaleTransition(
  scale: Tween(begin: 1.0, end: to).animate(secondary.by()),
  child: _dim(secondary, child, to: 0.7),
);

final _rising = MotionSpec(
  duration: const Duration(milliseconds: 420),
  reverseDuration: const Duration(milliseconds: 320),
  enter: (a, child) => SlideTransition(
    position: Tween(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(a.by()),
    child: FadeTransition(opacity: a.by(), child: child),
  ),
  covered: (s, child) => _shrink(s, child, 0.95),
);

final Map<ScreenMotion, MotionSpec> motionSlots = {
  ScreenMotion.detail: MotionSpec(
    duration: const Duration(milliseconds: 380),
    reverseDuration: const Duration(milliseconds: 300),
    enter: (a, child) => SlideTransition(
      position: Tween(
        begin: const Offset(0.22, 0),
        end: Offset.zero,
      ).animate(a.by()),
      child: FadeTransition(
        opacity: a.by(const Interval(0, 0.7, curve: Curves.easeOut)),
        child: child,
      ),
    ),
    covered: (s, child) => SlideTransition(
      position: Tween(
        begin: Offset.zero,
        end: const Offset(-0.08, 0),
      ).animate(s.by()),
      child: _dim(s, child),
    ),
  ),
  ScreenMotion.info: MotionSpec(
    duration: const Duration(milliseconds: 300),
    reverseDuration: const Duration(milliseconds: 240),
    enter: (a, child) => FadeTransition(
      opacity: a.by(),
      child: ScaleTransition(
        scale: Tween(begin: 0.94, end: 1.0).animate(a.by()),
        child: child,
      ),
    ),
    covered: (s, child) => _dim(s, child, to: 0.5),
  ),
  ScreenMotion.settings: _rising,
  ScreenMotion.room: _rising,
  ScreenMotion.yoru: MotionSpec(
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 320),
    enter: (a, child) => SlideTransition(
      position: Tween(
        begin: const Offset(0, -0.12),
        end: Offset.zero,
      ).animate(a.by()),
      child: FadeTransition(opacity: a.by(), child: child),
    ),
    covered: (s, child) => _shrink(s, child, 0.95),
  ),
  ScreenMotion.player: MotionSpec(
    duration: const Duration(milliseconds: 450),
    reverseDuration: const Duration(milliseconds: 350),
    enter: (a, child) => child,
    covered: (s, child) => _shrink(s, child, 0.94),
  ),
  ScreenMotion.fadeThrough: MotionSpec(
    duration: const Duration(milliseconds: 500),
    reverseDuration: const Duration(milliseconds: 300),
    enter: (a, child) => FadeTransition(
      opacity: a.by(const Interval(0.3, 1, curve: Curves.easeOut)),
      child: ScaleTransition(
        scale: Tween(
          begin: 0.92,
          end: 1.0,
        ).animate(a.by(const Interval(0.3, 1, curve: Curves.easeOutCubic))),
        child: child,
      ),
    ),
    covered: (s, child) => FadeTransition(
      opacity: Tween(
        begin: 1.0,
        end: 0.0,
      ).animate(s.by(const Interval(0, 0.3))),
      child: child,
    ),
  ),
};

class MotionRoute<T> extends PageRouteBuilder<T> {
  MotionRoute({required this.motion, required WidgetBuilder builder})
    : super(
        settings: RouteSettings(name: motion.name),
        transitionDuration: motionSlots[motion]!.duration,
        reverseTransitionDuration: motionSlots[motion]!.reverseDuration,
        pageBuilder: (context, _, _) => builder(context),
      );

  final ScreenMotion motion;
  late final _entering = Eased(animation!);
  late final _covering = Eased(secondaryAnimation!);

  Widget entering(Widget child) => motionSlots[motion]!.enter(_entering, child);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => motionSlots[motion]!.covered(_covering, entering(child));

  @override
  void dispose() {
    _entering.dispose();
    _covering.dispose();
    super.dispose();
  }

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) =>
      nextRoute is PageRoute &&
      !(nextRoute is MotionRoute && nextRoute.motion == ScreenMotion.player);
}

Future<T?> pushMotion<T>(
  BuildContext context,
  ScreenMotion motion,
  WidgetBuilder builder,
) => Navigator.of(
  context,
).push<T>(MotionRoute<T>(motion: motion, builder: builder));
