import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/widgets/page_swap.dart';

void main() {
  const frame = Duration(milliseconds: 16);
  final nav = GlobalKey<NavigatorState>();
  final pressed = <int>[];

  Widget swap(int value) => MaterialApp(
    navigatorKey: nav,
    home: _Host(value: value, pressed: pressed),
  );

  Future<void> go(WidgetTester tester, int value) async {
    tester.state<_HostState>(find.byType(_Host, skipOffstage: false)).go(value);
    await tester.pump();
  }

  int shown(WidgetTester tester) =>
      int.parse(tester.widget<Text>(find.byKey(const ValueKey('page'))).data!);
  double left(WidgetTester tester) =>
      tester.getTopLeft(find.byKey(const ValueKey('page'))).dx -
      tester.getTopLeft(find.byType(_Host)).dx;
  double seen(WidgetTester tester) => tester
      .widget<FadeTransition>(find.byKey(const ValueKey('fade')))
      .opacity
      .value;

  testWidgets('the old page leaves, then the new one glides in', (
    tester,
  ) async {
    for (final (from, to) in [(0, 2), (2, 1)]) {
      final side = (to - from).sign;
      await tester.pumpWidget(swap(from));
      await go(tester, to);
      expect((shown(tester), left(tester), seen(tester)), (from, 0, 1));

      final frames = <(int, double, double)>[];
      for (var ms = 0; ms < 240; ms += 16) {
        await tester.pump(frame);
        frames.add((shown(tester), left(tester), seen(tester)));
      }
      final old = frames.where((f) => f.$1 == from).toList();
      final fresh = frames.where((f) => f.$1 == to).toList();
      expect(old.length, inInclusiveRange(2, 4));
      expect(frames.sublist(0, old.length), old);
      expect(old.last.$2 * side, lessThan(0));
      expect(fresh.first.$2 * side, greaterThan(0));
      for (var i = 1; i < old.length; i++) {
        expect(old[i].$3, lessThan(old[i - 1].$3));
      }
      for (var i = 1; i < fresh.length; i++) {
        expect(fresh[i].$3, greaterThanOrEqualTo(fresh[i - 1].$3));
        expect(fresh[i].$2.abs(), lessThanOrEqualTo(fresh[i - 1].$2.abs()));
      }
      expect(frames.where((f) => f.$3 == 0).length, lessThan(2));
      expect(frames.last, (to, 0, 1));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('going back before the old page left keeps that page', (
    tester,
  ) async {
    await tester.pumpWidget(swap(0));
    await go(tester, 1);
    await tester.pump(const Duration(milliseconds: 32));
    final (dim, moved) = (seen(tester), left(tester));
    expect(dim, inExclusiveRange(0, 1));
    await go(tester, 0);
    expect((seen(tester), left(tester)), (dim, moved));
    for (var ms = 0; ms < 160; ms += 16) {
      final before = seen(tester);
      await tester.pump(frame);
      expect(shown(tester), 0);
      expect(seen(tester), greaterThanOrEqualTo(before));
    }
    expect((seen(tester), left(tester)), (1, 0));
  });

  testWidgets('quick random taps never jump and end on the last page', (
    tester,
  ) async {
    final random = math.Random(7);
    await tester.pumpWidget(swap(0));
    var last = 0;
    for (var i = 0; i < 120; i++) {
      last = random.nextInt(4);
      final (dim, moved) = (seen(tester), left(tester));
      await go(tester, last);
      expect(seen(tester), dim);
      if (dim > 0) expect(left(tester), moved);
      for (var n = random.nextInt(9); n > 0; n--) {
        final (page, before) = (shown(tester), seen(tester));
        await tester.pump(frame);
        final (now, after) = (shown(tester), seen(tester));
        expect((after - before).abs(), lessThan(0.45));
        if (now != page) expect(after, 0);
      }
    }
    await tester.pumpAndSettle();
    expect((shown(tester), left(tester), seen(tester)), (last, 0, 1));
  });

  testWidgets('a page on its way out cannot be pressed', (tester) async {
    pressed.clear();
    await tester.pumpWidget(swap(0));
    await tester.tapAt(const Offset(300, 300));
    await go(tester, 1);
    await tester.pump(frame);
    expect(shown(tester), 0);
    await tester.tapAt(const Offset(300, 300));
    await tester.pump(const Duration(milliseconds: 64));
    expect(shown(tester), 1);
    await tester.tapAt(const Offset(300, 300));
    expect(pressed, [0, 1]);
    await tester.pumpAndSettle();
  });

  testWidgets('it changes at once where nobody can see it', (tester) async {
    await tester.pumpWidget(swap(0));
    nav.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold()),
    );
    await tester.pumpAndSettle();
    await go(tester, 2);
    nav.currentState!.pop();
    await tester.pump();
    expect((shown(tester), left(tester), seen(tester)), (2, 0, 1));
    await tester.pumpAndSettle();
    await go(tester, 0);
    expect((shown(tester), seen(tester)), (2, 1));
    await tester.pumpAndSettle();
    expect(shown(tester), 0);
  });

  testWidgets('it changes at once with animations removed', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(swap(0));
    await go(tester, 2);
    expect((shown(tester), left(tester), seen(tester)), (2, 0, 1));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a rebuild without a change reaches the page', (tester) async {
    await tester.pumpWidget(swap(0));
    final host = tester.state<_HostState>(find.byType(_Host));
    host.relabel('hello');
    await tester.pump();
    expect(find.text('hello'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });
}

class _Host extends StatefulWidget {
  const _Host({required this.value, required this.pressed});

  final int value;
  final List<int> pressed;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late int _value = widget.value;
  String _label = '';

  void go(int value) => setState(() => _value = value);

  void relabel(String label) => setState(() => _label = label);

  @override
  Widget build(BuildContext context) => PageSwap<int>(
    value: _value,
    shift: (from, to) => Offset(16.0 * (to - from).sign, 0),
    builder: (context, shown, seen) => FadeTransition(
      key: const ValueKey('fade'),
      opacity: seen,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.pressed.add(shown),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$shown', key: const ValueKey('page')),
            Text(_label),
          ],
        ),
      ),
    ),
  );
}
