import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../app/motion.dart';
import 'cover_art.dart';

typedef PlayerPageBuilder = Widget Function(Key? key);

class PlayerMotion {
  PlayerMotion._();

  static const fingers = {
    PointerDeviceKind.touch,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
  };

  static const flick = 500.0;
  static const pull = 140.0;
  static const share = 0.35;
  static const side = 28.0;
  static const solid = 0.06;
  static const ready = 0.95;
  static const veil = 0.4;
  static const fill = Color(0xFF242424);
  static const pillOut = Interval(0, 0.26, curve: Curves.easeOut);
  static const fillOut = Interval(0.02, 0.45, curve: Curves.easeInOut);
  static const contentIn = Interval(0.48, 0.96, curve: Curves.easeInOut);
  static const dockOut = Interval(0, 0.45, curve: Curves.easeInOut);

  static final opening = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 210,
    ratio: 1,
  );
  static final closing = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 260,
    ratio: 1,
  );

  static const _start = 0.0001;
  static const _fastest = 14.0;

  static double calm(SpringDescription spring, double gap, double speed) {
    final most = math.sqrt(spring.stiffness / spring.mass) * gap.abs();
    return gap < 0 ? math.min(speed, most) : math.max(speed, -most);
  }

  static Simulation land(
    double from, {
    required bool open,
    double speed = 0,
    bool still = false,
  }) {
    final to = open ? 1.0 : 0.0;
    if (still) return _Jump(to);
    final spring = open ? opening : closing;
    return _Landing(
      spring,
      from,
      to,
      calm(spring, from - to, speed.clamp(-_fastest, _fastest)),
    );
  }
}

class _Jump extends Simulation {
  _Jump(this.to);

  final double to;

  @override
  double x(double time) => to;

  @override
  double dx(double time) => 0;

  @override
  bool isDone(double time) => true;
}

class _Landing extends Simulation {
  _Landing(SpringDescription spring, double from, this.to, double speed)
    : _spring = SpringSimulation(
        spring,
        from,
        to,
        speed,
        tolerance: const Tolerance(distance: 0.001, velocity: 0.02),
      );

  final double to;
  final SpringSimulation _spring;

  bool _there(double time) =>
      to > 0 ? _spring.x(time) >= to : _spring.x(time) <= to;

  @override
  double x(double time) => isDone(time) ? to : _spring.x(time);

  @override
  double dx(double time) => isDone(time) ? 0 : _spring.dx(time);

  @override
  bool isDone(double time) => _spring.isDone(time) || _there(time);
}

mixin PlayerHold {
  NavigatorState get host;

  AnimationController get progress;

  DockPillState? get dock;

  bool get free;

  void take();

  void settle({required bool open, double speed = 0});

  late final hand = PlayerHand._(this);

  bool get still => MediaQuery.maybeDisableAnimationsOf(host.context) ?? false;

  RenderBox? get stage =>
      host.overlay?.context.findRenderObject() as RenderBox?;

  double get travel {
    final stage = this.stage;
    if (stage == null || !stage.hasSize) return 1;
    final top = dock?.rectIn(stage)?.top ?? stage.size.height;
    return math.max(top, 1);
  }
}

class PlayerHand {
  PlayerHand._(this._hold);

  final PlayerHold _hold;
  bool _held = false;
  bool? _bound;
  double _origin = 0;

  AnimationController get _progress => _hold.progress;

  void down([DragDownDetails? _]) {
    if (!_hold.free || _held || !_progress.isAnimating) return;
    _bound = _progress.status == AnimationStatus.forward;
    _progress.stop();
  }

  void start([DragStartDetails? _]) {
    if (!_hold.free) return;
    _held = true;
    _origin = _progress.value;
    _bound ??= _origin > 0.5;
    _progress.stop();
    _hold.take();
  }

  void move(DragUpdateDetails d) {
    if (!_held || !_hold.free) return;
    _progress.value = _progress.value - d.delta.dy / _hold.travel;
  }

  bool? _letGo() {
    final bound = _bound;
    _bound = null;
    _held = false;
    return _hold.free ? bound : null;
  }

  void end(DragEndDetails d) {
    if (!_held) return;
    final bound = _letGo();
    if (bound == null) return;
    final travel = _hold.travel;
    final speed = d.primaryVelocity ?? 0;
    final moved = (_progress.value - _origin) * travel;
    final room = (bound ? _origin : 1 - _origin) * travel;
    final need = math.min(
      math.min(PlayerMotion.pull, travel * PlayerMotion.share),
      room / 2,
    );
    final open = speed.abs() >= PlayerMotion.flick
        ? speed < 0
        : bound
        ? moved > -need
        : moved > need;
    _hold.settle(open: open, speed: -speed / travel);
  }

  void cancel() {
    final bound = _letGo();
    if (bound != null) _hold.settle(open: bound);
  }
}

class PlayerRoute extends MotionRoute<void> with PlayerHold {
  PlayerRoute({
    required PlayerPageBuilder page,
    double from = 0,
    double speed = 0,
  }) : this._(page, GlobalKey(), from, speed);

  PlayerRoute._(PlayerPageBuilder page, Key key, this.from, this.speed)
    : super(motion: ScreenMotion.player, builder: (_) => page(key));

  final double from;
  final double speed;
  final _touches = <int>{};
  Route<dynamic>? _under;
  bool _leaving = false;

  static PlayerRoute? _shown;

  static Future<void> open(BuildContext context, PlayerPageBuilder page) async {
    final navigator = Navigator.of(context);
    final shown = _shown;
    if (shown != null &&
        shown.isActive &&
        !shown.isCurrent &&
        shown.navigator == navigator) {
      return navigator.popUntil((route) => route == shown);
    }
    final from = DockPill.under(ModalRoute.of(context))?._letGo() ?? 0;
    await navigator.push(PlayerRoute(page: page, from: from));
  }

  @override
  NavigatorState get host => navigator!;

  @override
  AnimationController get progress => controller!;

  @override
  DockPillState? get dock => DockPill.under(_under);

  @override
  bool get free => isActive;

  @override
  void didChangePrevious(Route<dynamic>? previousRoute) {
    super.didChangePrevious(previousRoute);
    _under = previousRoute;
  }

  @override
  AnimationController createAnimationController() =>
      super.createAnimationController()
        ..value = still ? 1 : math.max(from, PlayerMotion._start);

  @override
  void install() {
    super.install();
    _shown = this;
    progress.addStatusListener((_) => _leave());
  }

  @override
  Simulation createSimulation({required bool forward}) => PlayerMotion.land(
    progress.value,
    open: forward,
    speed: forward ? speed : progress.velocity,
    still: still,
  );

  @override
  bool didPop(void result) {
    _setLeaving(false);
    return super.didPop(result);
  }

  @override
  void dispose() {
    if (_shown == this) _shown = null;
    _setLeaving(false);
    super.dispose();
  }

  void _setLeaving(bool on) {
    if (on == _leaving) return;
    _leaving = on;
    _touches.clear();
    final router = GestureBinding.instance.pointerRouter;
    on ? router.addGlobalRoute(_watch) : router.removeGlobalRoute(_watch);
  }

  void _watch(PointerEvent event) {
    if (event is PointerDownEvent) _touches.add(event.pointer);
    if (event is! PointerUpEvent && event is! PointerCancelEvent) return;
    _touches.remove(event.pointer);
    _leave();
  }

  void _leave() {
    if (!_leaving || _touches.isNotEmpty || !progress.isDismissed) return;
    _setLeaving(false);
    if (!isActive) return;
    isCurrent ? navigator!.pop() : navigator!.removeRoute(this);
  }

  @override
  void take() => _setLeaving(false);

  @override
  void settle({required bool open, double speed = 0}) {
    _setLeaving(!open);
    if (open && progress.isCompleted) return;
    final way = PlayerMotion.land(
      progress.value,
      open: open,
      speed: speed,
      still: still,
    );
    open ? progress.animateWith(way) : progress.animateBackWith(way);
    changedInternalState();
  }

  @override
  Widget entering(Widget child) => PlayerMorph(hold: this, child: child);
}

class _Pull with PlayerHold {
  _Pull(this.dock, this.host) {
    progress.addStatusListener(_onStatus);
    host.overlay!.insert(_entry);
  }

  @override
  final DockPillState dock;

  @override
  final NavigatorState host;

  final _page = GlobalKey();

  @override
  late final progress = AnimationController(vsync: host);

  late final _entry = OverlayEntry(
    builder: (_) => ExcludeSemantics(
      child: PlayerMorph(hold: this, child: dock.widget.page(_page)),
    ),
  );

  bool byDock = true;
  bool _gone = false;
  bool _back = false;

  @override
  bool get free => !_gone;

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && _back) drop();
  }

  @override
  void take() => _back = false;

  @override
  void settle({required bool open, double speed = 0}) {
    byDock = false;
    if (open) {
      host.push(PlayerRoute._(dock.widget.page, _page, progress.value, speed));
      return drop();
    }
    if (progress.isDismissed) return drop();
    _back = true;
    progress.animateBackWith(
      PlayerMotion.land(
        progress.value,
        open: false,
        speed: speed,
        still: still,
      ),
    );
  }

  void drop() {
    if (_gone) return;
    _gone = true;
    progress.stop();
    if (dock._pull == this) dock._pull = null;
    _entry.remove();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _entry.dispose();
      progress.dispose();
    });
  }
}

class DockLift extends ValueNotifier<double> {
  DockLift() : super(0);

  Object? _holder;
  bool _alive = true;

  void _adopt(Object holder) => _holder = holder;

  void _follow(Object holder, double t) {
    if (_holder == holder) value = t;
  }

  void _free(Object holder) {
    if (_holder != holder) return;
    _holder = null;
    if (value == 0) return;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        if (_alive && _holder == null) value = 0;
      })
      ..ensureVisualUpdate();
  }

  @override
  void dispose() {
    _alive = false;
    super.dispose();
  }
}

class DockPill extends StatefulWidget {
  const DockPill({
    super.key,
    required this.page,
    required this.copy,
    required this.child,
    this.lift,
  });

  final PlayerPageBuilder page;
  final Widget copy;
  final Widget child;
  final DockLift? lift;

  static DockPillState? under(Route<dynamic>? route) {
    if (route == null) return null;
    for (final dock in DockPillState._all) {
      if (dock._route == route) return dock;
    }
    return null;
  }

  @override
  State<DockPill> createState() => DockPillState();
}

class DockPillState extends State<DockPill> {
  static final _all = <DockPillState>{};

  final _own = DockLift();
  Route<dynamic>? _route;
  _PillCoverState? _cover;
  _Pull? _pull;

  DockLift get lift => widget.lift ?? _own;

  static Rect? _rectOf(State? state, RenderBox stage) {
    if (state == null || !state.mounted) return null;
    final box = state.context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: stage) & box.size;
  }

  Rect? rectIn(RenderBox stage) => _rectOf(this, stage);

  Rect? coverIn(RenderBox stage) => _rectOf(_cover, stage);

  double? _letGo() {
    final pull = _pull;
    if (pull == null) return null;
    final at = pull.progress.value;
    pull.drop();
    return at;
  }

  @override
  void initState() {
    super.initState();
    _all.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    _all.remove(this);
    _pull?.drop();
    _own.dispose();
    super.dispose();
  }

  void _start(DragStartDetails d) => _pull
    ?..byDock = true
    ..hand.start(d);

  void _move(DragUpdateDetails d) {
    var pull = _pull;
    if (pull == null) {
      if (d.delta.dy >= 0) return;
      pull = _pull = _Pull(this, Navigator.of(context))..hand.start();
    }
    if (pull.byDock) pull.hand.move(d);
  }

  void _end(DragEndDetails d) {
    final pull = _pull;
    if (pull != null && pull.byDock) pull.hand.end(d);
  }

  void _cancel() {
    final pull = _pull;
    if (pull != null && pull.byDock) pull.hand.cancel();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    supportedDevices: PlayerMotion.fingers,
    excludeFromSemantics: true,
    onVerticalDragStart: _start,
    onVerticalDragUpdate: _move,
    onVerticalDragEnd: _end,
    onVerticalDragCancel: _cancel,
    child: Listener(
      onPointerDown: (_) => _cover?.warm(),
      child: ValueListenableBuilder(
        valueListenable: lift,
        builder: (context, t, child) =>
            Opacity(opacity: t > PlayerMotion.solid ? 0 : 1, child: child),
        child: RepaintBoundary(child: widget.child),
      ),
    ),
  );
}

class DockSink extends StatelessWidget {
  const DockSink({
    super.key,
    required this.lift,
    required this.by,
    required this.child,
  });

  final DockLift lift;
  final double by;
  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: ValueListenableBuilder(
      valueListenable: lift,
      builder: (context, t, child) => Transform.translate(
        offset: Offset(0, by * PlayerMotion.dockOut.transform(t)),
        child: child,
      ),
      child: RepaintBoundary(child: child),
    ),
  );
}

class PillCover extends StatefulWidget {
  const PillCover({super.key, required this.coverKey});

  static const size = 42.0;
  static (Size, double)? _landed;

  final String coverKey;

  static void remember(BuildContext context, double size) =>
      _landed = (MediaQuery.sizeOf(context), size);

  static double? _landingOn(Size screen) {
    final landed = _landed;
    if (landed != null && landed.$1 == screen) return landed.$2;
    return screen.height > screen.width
        ? screen.width - 2 * PlayerMotion.side
        : null;
  }

  @override
  State<PillCover> createState() => _PillCoverState();
}

class _PillCoverState extends State<PillCover> {
  DockPillState? _dock;

  @override
  void initState() {
    super.initState();
    _dock = context.findAncestorStateOfType<DockPillState>();
    _dock?._cover = this;
  }

  void warm() {
    final size = PillCover._landingOn(MediaQuery.sizeOf(context));
    if (size == null) return;
    final image = CoverArt.imageOf(context, widget.coverKey, size);
    if (image == null) return;
    unawaited(precacheImage(image, context, onError: (_, _) {}));
  }

  @override
  void dispose() {
    if (_dock?._cover == this) _dock?._cover = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: _CoverAway.of(context) ? 0 : 1,
    child: CoverArt(
      coverKey: widget.coverKey,
      size: PillCover.size,
      circle: true,
    ),
  );
}

class _CoverAway extends InheritedWidget {
  const _CoverAway({required this.away, required super.child});

  final bool away;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CoverAway>()?.away ?? false;

  @override
  bool updateShouldNotify(_CoverAway old) => away != old.away;
}

class PlayerMorph extends StatefulWidget {
  const PlayerMorph({super.key, required this.hold, required this.child});

  final PlayerHold hold;
  final Widget child;

  static PlayerMorphState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MorphScope>()?.morph;

  @override
  State<PlayerMorph> createState() => PlayerMorphState();
}

class PlayerMorphState extends State<PlayerMorph> {
  final from = ValueNotifier<Rect?>(null);
  final settled = ValueNotifier<bool>(false);
  final _ready = ValueNotifier<bool>(false);
  Rect? coverFrom;
  DockPillState? _dock;
  DockLift? _lift;
  double _pixels = 1;

  late final AnimationController progress = widget.hold.progress;
  late final Animation<double> content = progress.drive(
    CurveTween(curve: PlayerMotion.contentIn),
  );
  late final Animation<double> pill = progress.drive(
    Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: PlayerMotion.pillOut)),
  );
  late final Animation<double> _shown = progress.drive(
    CurveTween(curve: const Interval(0, PlayerMotion.solid)),
  );

  RenderBox? get root => context.findRenderObject() as RenderBox?;

  Widget? get copy => _dock?.widget.copy;

  @override
  void initState() {
    super.initState();
    _measure();
    settled.value = progress.isCompleted;
    _ready.value = progress.value >= PlayerMotion.ready;
    progress
      ..addListener(_tick)
      ..addStatusListener(_onStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pixels = MediaQuery.devicePixelRatioOf(context);
  }

  @override
  void dispose() {
    progress
      ..removeListener(_tick)
      ..removeStatusListener(_onStatus);
    _lift?._free(this);
    from.dispose();
    settled.dispose();
    _ready.dispose();
    super.dispose();
  }

  void _measure() {
    final dock = _dock = widget.hold.dock;
    if (dock?.lift != _lift) {
      _lift?._free(this);
      _lift = dock?.lift?.._adopt(this);
    }
    final stage = widget.hold.stage;
    if (stage == null || !stage.hasSize) return;
    from.value = dock?.rectIn(stage) ?? from.value;
    coverFrom = dock?.coverIn(stage);
  }

  void _tick() {
    _measure();
    _ready.value = progress.value >= PlayerMotion.ready;
    _lift?._follow(this, progress.value);
  }

  void _onStatus(AnimationStatus status) =>
      settled.value = status == AnimationStatus.completed;

  double _whole(double edge) => (edge * _pixels).roundToDouble() / _pixels;

  RRect window(Size size) {
    final t = progress.value;
    final start =
        from.value ??
        Rect.fromLTWH(16, size.height + 8, math.max(size.width - 32, 0), 58);
    final at = Rect.lerp(start, Offset.zero & size, t)!;
    return RRect.fromLTRBR(
      _whole(at.left),
      _whole(at.top),
      _whole(at.right),
      _whole(at.bottom),
      Radius.circular(lerpDouble(start.height / 2, 0, t)!),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hand = widget.hold.hand;
    return _MorphScope(
      morph: this,
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: CustomPaint(
                painter: _Shade(
                  progress,
                  (t) => Colors.black.withValues(
                    alpha: t < 1 ? PlayerMotion.veil * t : 0,
                  ),
                ),
              ),
            ),
            FadeTransition(
              opacity: _shown,
              child: ClipRRect(
                clipper: _WindowClip(this),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onVerticalDragDown: hand.down,
                  onVerticalDragStart: hand.start,
                  onVerticalDragUpdate: hand.move,
                  onVerticalDragEnd: hand.end,
                  onVerticalDragCancel: hand.cancel,
                  child: ValueListenableBuilder(
                    valueListenable: _ready,
                    builder: (context, ready, child) =>
                        IgnorePointer(ignoring: !ready, child: child),
                    child: RepaintBoundary(child: widget.child),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MorphScope extends InheritedWidget {
  const _MorphScope({required this.morph, required super.child});

  final PlayerMorphState morph;

  @override
  bool updateShouldNotify(_MorphScope old) => morph != old.morph;
}

class _WindowClip extends CustomClipper<RRect> {
  _WindowClip(this.morph) : super(reclip: morph.progress);

  final PlayerMorphState morph;

  @override
  RRect getClip(Size size) => morph.window(size);

  @override
  bool shouldReclip(_WindowClip old) => old.morph != morph;
}

class _Shade extends CustomPainter {
  _Shade(this.progress, this.color) : super(repaint: progress);

  final Animation<double> progress;
  final Color Function(double t) color;

  @override
  void paint(Canvas canvas, Size size) {
    final shade = color(progress.value);
    if (shade.a > 0) {
      canvas.drawRect(Offset.zero & size, Paint()..color = shade);
    }
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_Shade old) => old.progress != progress;
}

class MorphGround extends StatelessWidget {
  const MorphGround({super.key, required this.coverLeaves});

  final bool coverLeaves;

  @override
  Widget build(BuildContext context) {
    final morph = PlayerMorph.maybeOf(context);
    if (morph == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                painter: _Shade(
                  morph.progress,
                  (t) => PlayerMotion.fill.withValues(
                    alpha: 1 - PlayerMotion.fillOut.transform(t),
                  ),
                ),
              ),
            ),
            ValueListenableBuilder(
              valueListenable: morph.settled,
              builder: (context, settled, _) => settled
                  ? const SizedBox.shrink()
                  : ValueListenableBuilder(
                      valueListenable: morph.from,
                      builder: (context, rect, _) => _copy(morph, rect),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _copy(PlayerMorphState morph, Rect? rect) {
    final copy = morph.copy;
    if (rect == null || copy == null) return const SizedBox.shrink();
    return Stack(
      children: [
        Positioned.fromRect(
          rect: rect,
          child: FadeTransition(
            opacity: morph.pill,
            child: RepaintBoundary(
              child: Material(
                type: MaterialType.transparency,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.15,
                  child: _CoverAway(
                    away: coverLeaves && morph.coverFrom != null,
                    child: copy,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class MorphReveal extends StatelessWidget {
  const MorphReveal({super.key, this.on = true, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final morph = PlayerMorph.maybeOf(context);
    if (morph == null) return child;
    return FadeTransition(
      opacity: on ? morph.content : kAlwaysCompleteAnimation,
      child: child,
    );
  }
}

class MorphCover extends StatelessWidget {
  const MorphCover({super.key, this.on = true, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final morph = PlayerMorph.maybeOf(context);
    if (morph == null) return child;
    return RepaintBoundary(
      child: _CoverLift(
        morph: on ? morph : null,
        child: RepaintBoundary(child: child),
      ),
    );
  }
}

class _CoverLift extends SingleChildRenderObjectWidget {
  const _CoverLift({required this.morph, required super.child});

  final PlayerMorphState? morph;

  @override
  RenderCoverLift createRenderObject(BuildContext context) =>
      RenderCoverLift(morph);

  @override
  void updateRenderObject(BuildContext context, RenderCoverLift lift) =>
      lift.morph = morph;
}

class RenderCoverLift extends RenderProxyBox {
  RenderCoverLift(this._morph);

  PlayerMorphState? _morph;

  set morph(PlayerMorphState? value) {
    if (value == _morph) return;
    if (attached) _morph?.progress.removeListener(markNeedsPaint);
    _morph = value;
    if (attached) value?.progress.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _morph?.progress.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _morph?.progress.removeListener(markNeedsPaint);
    super.detach();
  }

  Matrix4? get _flight {
    final morph = _morph;
    final from = morph?.coverFrom;
    if (morph == null || from == null || size.isEmpty) return null;
    final t = morph.progress.value;
    final root = morph.root;
    if (t >= 1 || root == null) return null;
    final back = Matrix4.tryInvert(getTransformTo(root));
    if (back == null) return null;
    final at = Rect.lerp(
      MatrixUtils.transformRect(back, from),
      Offset.zero & size,
      t,
    )!;
    return Matrix4.translationValues(at.left, at.top, 0)
      ..scaleByDouble(at.width / size.width, at.height / size.height, 1, 1);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final flight = _flight;
    if (flight != null) transform.multiply(flight);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _flight,
        position: position,
        hitTest: (result, position) =>
            super.hitTestChildren(result, position: position),
      );

  @override
  void paint(PaintingContext context, Offset offset) {
    final flight = _flight;
    if (flight == null) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      flight,
      super.paint,
      oldLayer: layer as TransformLayer?,
    );
  }
}

class MorphRound extends StatelessWidget {
  const MorphRound({
    super.key,
    this.on = true,
    required this.radius,
    required this.child,
  });

  final bool on;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final morph = PlayerMorph.maybeOf(context);
    if (morph == null) return child;
    return ClipRRect(clipper: _RoundClip(morph, radius, on), child: child);
  }
}

class _RoundClip extends CustomClipper<RRect> {
  _RoundClip(this.morph, this.radius, this.on) : super(reclip: morph.progress);

  final PlayerMorphState morph;
  final double radius;
  final bool on;

  @override
  RRect getClip(Size size) {
    final t = morph.progress.value;
    final from = morph.coverFrom;
    final whole = Offset.zero & size;
    if (!on || t >= 1 || from == null) {
      return RRect.fromRectAndRadius(whole.inflate(2), Radius.circular(radius));
    }
    final shown = lerpDouble(from.width, size.width, t)!;
    final corner = lerpDouble(from.width / 2, radius, t)!;
    return RRect.fromRectAndRadius(
      whole,
      Radius.circular(corner * size.width / shown),
    );
  }

  @override
  bool shouldReclip(_RoundClip old) =>
      old.morph != morph || old.radius != radius || old.on != on;
}
