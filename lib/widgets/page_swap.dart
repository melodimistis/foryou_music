import 'package:flutter/widgets.dart';

typedef SwapBuilder<T> =
    Widget Function(BuildContext context, T shown, Animation<double> seen);

class PageSwap<T> extends StatefulWidget {
  const PageSwap({
    super.key,
    required this.value,
    required this.builder,
    this.shift,
  });

  static const leave = Duration(milliseconds: 60);
  static const enter = Duration(milliseconds: 140);

  final T value;
  final SwapBuilder<T> builder;
  final Offset Function(T from, T to)? shift;

  static bool seenNow(BuildContext context) =>
      TickerMode.valuesOf(context).enabled && Visibility.of(context);

  @override
  State<PageSwap<T>> createState() => _PageSwapState<T>();
}

class _PageSwapState<T> extends State<PageSwap<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _seen;
  late T _shown = widget.value;
  late Widget _page = _build();
  Offset _apart = Offset.zero;
  bool _wasSeen = true;

  Offset get _way => widget.shift?.call(_shown, widget.value) ?? Offset.zero;

  Widget _build() =>
      Builder(builder: (context) => widget.builder(context, _shown, _seen));

  @override
  void initState() {
    super.initState();
    _seen = AnimationController(vsync: this, value: 1)
      ..addStatusListener((status) {
        if (status == AnimationStatus.dismissed) _change();
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _wasSeen = PageSwap.seenNow(context);
  }

  @override
  void didUpdateWidget(PageSwap<T> old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value) _swap();
    _page = _build();
  }

  void _swap() {
    if (!_wasSeen || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _shown = widget.value;
      _seen.value = 1;
    } else if (widget.value == _shown) {
      _enter();
    } else {
      if (_seen.isCompleted) _apart = _way * -0.5;
      _seen.animateBack(0, duration: PageSwap.leave, curve: Curves.easeOut);
    }
  }

  void _change() {
    setState(() {
      _apart = _way;
      _shown = widget.value;
      _page = _build();
    });
    _enter();
  }

  void _enter() =>
      _seen.animateTo(1, duration: PageSwap.enter, curve: Curves.easeOutCubic);

  @override
  void dispose() {
    _seen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = IgnorePointer(ignoring: _shown != widget.value, child: _page);
    if (widget.shift == null) return page;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _seen,
        builder: (context, child) => Transform.translate(
          offset: _apart * (1 - _seen.value),
          child: child,
        ),
        child: page,
      ),
    );
  }
}
