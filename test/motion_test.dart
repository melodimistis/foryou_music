import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/app/motion.dart';

void main() {
  test('every screen motion has a slot', () {
    expect(motionSlots.keys.toSet(), ScreenMotion.values.toSet());
  });

  for (final motion in ScreenMotion.values) {
    testWidgets('${motion.name}: pushes, settles fully visible, pops', (
      tester,
    ) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Text('base')),
        ),
      );
      nav.currentState!.push(
        MotionRoute<void>(
          motion: motion,
          builder: (_) => const Scaffold(body: Center(child: Text('next'))),
        ),
      );
      await tester.pump();
      await tester.pump(motionSlots[motion]!.duration ~/ 2);
      expect(find.text('next'), findsOneWidget);
      await tester.pumpAndSettle();

      final route = ModalRoute.of(tester.element(find.text('next')))!;
      expect(route, isA<MotionRoute<void>>());
      expect((route as MotionRoute).motion, motion);
      expect(route.settings.name, motion.name);
      expect(tester.getTopLeft(find.byType(Scaffold).last), Offset.zero);

      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('next'), findsNothing);
      expect(find.text('base'), findsOneWidget);
    });
  }

  for (final under in [ScreenMotion.detail, ScreenMotion.fadeThrough]) {
    testWidgets('${under.name} page stays in place under the player', (
      tester,
    ) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Text('base')),
        ),
      );
      nav.currentState!.push(
        MotionRoute<void>(
          motion: under,
          builder: (_) => const Scaffold(body: Text('under')),
        ),
      );
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(find.text('under'));

      double opacity() => tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.text('under'),
              matching: find.byType(FadeTransition),
            ),
          )
          .fold(1.0, (v, f) => v * f.opacity.value);

      nav.currentState!.push(
        MotionRoute<void>(
          motion: ScreenMotion.player,
          builder: (_) => const SizedBox.shrink(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(opacity(), 1.0);
      expect(tester.getTopLeft(find.text('under')), before);

      nav.currentState!.push(
        MotionRoute<void>(
          motion: ScreenMotion.detail,
          builder: (_) => const Scaffold(body: Text('top')),
        ),
      );
      await tester.pumpAndSettle();
      nav.currentState!.pop();
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      nav.currentState!.push(
        MotionRoute<void>(
          motion: ScreenMotion.detail,
          builder: (_) => const Scaffold(body: Text('top')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        opacity() < 1.0 || tester.getTopLeft(find.text('under')) != before,
        isTrue,
      );
    });
  }

  for (final under in ScreenMotion.values) {
    testWidgets('${under.name} page stays in place under a dialog', (
      tester,
    ) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Text('base')),
        ),
      );
      nav.currentState!.push(
        MotionRoute<void>(
          motion: under,
          builder: (_) => const Scaffold(body: Text('under')),
        ),
      );
      await tester.pumpAndSettle();
      final before = tester.getRect(find.text('under'));

      showGeneralDialog<void>(
        context: nav.currentContext!,
        pageBuilder: (_, _, _) => const Text('menu'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(find.text('menu'), findsOneWidget);
      expect(tester.getRect(find.text('under')), before);
      final faded = tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.text('under'),
              matching: find.byType(FadeTransition),
            ),
          )
          .fold(1.0, (v, f) => v * f.opacity.value);
      expect(faded, 1.0);
    });
  }

  testWidgets('Yoru comes down from the top', (tester) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: const Scaffold(body: Text('base')),
      ),
    );
    nav.currentState!.push(
      MotionRoute<void>(
        motion: ScreenMotion.yoru,
        builder: (_) => const Scaffold(body: Text('yoru')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getTopLeft(find.byType(Scaffold).last).dy, lessThan(0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(Scaffold).last), Offset.zero);
  });

  for (final motion in ScreenMotion.values) {
    if (motion == ScreenMotion.player) continue;
    testWidgets('${motion.name}: back mid entrance turns around from there', (
      tester,
    ) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Text('base')),
        ),
      );
      final page = find.text('next');
      (Rect, double) look() => (
        tester.getRect(page),
        tester
            .widgetList<FadeTransition>(
              find.ancestor(of: page, matching: find.byType(FadeTransition)),
            )
            .fold(1.0, (v, f) => v * f.opacity.value),
      );

      for (final share in [0.35, 0.5, 0.7]) {
        nav.currentState!.push(
          MotionRoute<void>(
            motion: motion,
            builder: (_) => const Scaffold(body: Text('next')),
          ),
        );
        await tester.pump();
        await tester.pump(motionSlots[motion]!.duration * (share - 0.05));
        final (earlier, _) = look();
        await tester.pump(motionSlots[motion]!.duration * 0.05);
        final (place, seen) = look();
        final pace = (place.topLeft - earlier.topLeft).distance;

        nav.currentState!.pop();
        await tester.pump();
        expect(look(), (place, seen));
        await tester.pump(const Duration(milliseconds: 16));
        final (after, dimmer) = look();
        expect((after.topLeft - place.topLeft).distance, lessThan(pace + 4));
        expect((seen - dimmer).abs(), lessThan(0.2));
        await tester.pumpAndSettle();
        expect(page, findsNothing);
      }
    });
  }

  testWidgets('a closed page leaves none of its curves behind', (tester) async {
    var curves = 0;
    void count(ObjectEvent event) {
      if (event.object is! CurvedAnimation) return;
      if (event is ObjectCreated) curves++;
      if (event is ObjectDisposed) curves--;
    }

    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: const Scaffold(body: Text('base')),
      ),
    );
    FlutterMemoryAllocations.instance.addListener(count);
    addTearDown(() => FlutterMemoryAllocations.instance.removeListener(count));
    for (final motion in ScreenMotion.values) {
      nav.currentState!.push(
        MotionRoute<void>(
          motion: motion,
          builder: (_) => const Scaffold(body: Text('next')),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(curves, lessThan(12), reason: motion.name);
      nav.currentState!.pop();
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(curves, 0, reason: motion.name);
    }
  });

  test('every AnimatedSwitcher survives going back within its fade', () {
    final open = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final text = file.readAsStringSync();
      for (final m in 'AnimatedSwitcher('.allMatches(text)) {
        var depth = 0;
        var end = m.end - 1;
        do {
          if (text[end] == '(') depth++;
          if (text[end] == ')') depth--;
          end++;
        } while (depth > 0);
        if (!text.substring(m.start, end).contains('transitionBuilder:')) {
          open.add(file.path);
        }
      }
    }
    expect(open, isEmpty);
  });
}
