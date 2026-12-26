import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/easter_eggs/ambient/garland.dart';
import 'package:foryou_music/easter_eggs/ambient/snow.dart';
import 'package:foryou_music/easter_eggs/ambient/snow_field.dart';
import 'package:foryou_music/easter_eggs/ambient/snow_heart.dart';
import 'package:foryou_music/easter_eggs/ambient/snow_ledge.dart';
import 'package:foryou_music/easter_eggs/ambient/snow_man.dart';
import 'package:foryou_music/easter_eggs/ambient/snow_pile.dart';
import 'package:foryou_music/easter_eggs/ambient/snow_words.dart';
import 'package:foryou_music/easter_eggs/easter_egg_controller.dart';
import 'package:foryou_music/easter_eggs/easter_egg_layer.dart';
import 'package:foryou_music/easter_eggs/egg_entry.dart';
import 'package:foryou_music/easter_eggs/lyric_effects.dart';
import 'package:foryou_music/easter_eggs/moments.dart';
import 'package:foryou_music/models/lyrics.dart';
import 'package:foryou_music/easter_eggs/registry.dart';
import 'package:foryou_music/providers/player_controller.dart';
import 'package:foryou_music/widgets/faded_edges.dart';
import 'package:provider/provider.dart';

import 'fakes/fake_engine.dart';

const area = Size(400, 800);

SnowField fieldOf([SnowPiece piece = const SnowPiece()]) =>
    SnowField(random: math.Random(4))
      ..layout(area, area.height)
      ..begin(piece);

void run(SnowField field, double seconds, [void Function()? each]) {
  for (var t = 0.0; t < seconds; t += 1 / 60) {
    each?.call();
    field.step(1 / 60);
  }
}

Float32List letters(double width, double Function(int x) top) =>
    Float32List.fromList([for (var x = 0; x < width; x++) top(x)]);

SnowPile ledge(SnowField field, Rect at, {SnowLay lay = SnowLay.cap}) {
  final pile = SnowPile(lay: lay, limit: 13, locate: () => at);
  lay == SnowLay.cap
      ? pile.rest(at.width, radius: 18)
      : pile.restOn(at.width, 32, letters(at.width, (_) => 10));
  field.attach(pile);
  return pile;
}

SnowBall rolled(SnowField field, double from, {double length = 700}) {
  final at = Offset(from, area.height - 10);
  field.grab(const GrabSnow(sideways: false), at);
  final ball = field.balls.last;
  for (var d = 0.0; d < length; d += 10) {
    field.roll(ball, Offset(from + (d ~/ 60).isEven.toWay * d % 60, 795));
  }
  return ball;
}

extension on bool {
  double get toWay => this ? 1 : -1;
}

void dropOn(
  SnowField field,
  Offset at, {
  double radius = 18,
  double wait = 1.5,
}) {
  field.balls.add(SnowBall(at: at.translate(0, -110), radius: radius));
  run(field, wait);
}

SnowField withSnowman([int more = 0]) {
  final field = fieldOf();
  run(field, 20);
  final body = rolled(field, 200);
  field.release(body, Offset.zero);
  run(field, 0.5);
  dropOn(field, body.at);
  for (var i = 0; i < more; i++) {
    dropOn(field, field.men.single.head.at);
  }
  return field;
}

void main() {
  group('snow field', () {
    test('flakes stay within the limit and freeze when the pace is zero', () {
      final field = fieldOf(const SnowPiece(flakes: 500));
      run(field, 12);
      final alive = field.flakes.where((f) => f.alive).toList();
      expect(alive.length, inInclusiveRange(30, SnowField.maxFlakes));
      field
        ..pace = 0
        ..level = 0;
      final before = [for (final f in alive) f.at.dy];
      run(field, 1);
      for (final (i, f) in alive.indexed) {
        expect(f.at.dy, closeTo(before[i], 0.01));
      }
    });

    test('snow settles on ledges, words fill faster, up to their limit', () {
      final field = fieldOf();
      final cover = ledge(field, const Rect.fromLTWH(50, 200, 300, 1));
      final word = ledge(
        field,
        const Rect.fromLTWH(50, 500, 80, 1),
        lay: SnowLay.word,
      );
      run(field, 2);
      expect(word.fullness, greaterThan(0.8));
      expect(cover.fullness, inExclusiveRange(0.02, 0.4));
      run(field, 60);
      expect(cover.fullness, greaterThan(0.8));
      expect(cover.tallest, lessThanOrEqualTo(cover.limit * 1.1));
      expect(field.ground!.fullness, greaterThan(0.8));
    });

    test('a cover shown later already has snow, a new word does not', () {
      final field = fieldOf();
      run(field, 30);
      final cover = ledge(field, const Rect.fromLTWH(50, 200, 300, 1));
      final word = ledge(
        field,
        const Rect.fromLTWH(50, 500, 80, 1),
        lay: SnowLay.word,
      );
      expect(cover.fullness, greaterThan(0.6));
      expect(word.fullness, 0);
    });

    test('a ledge that goes away lets its snow slide off as powder', () {
      final field = fieldOf();
      final word = ledge(
        field,
        const Rect.fromLTWH(50, 300, 120, 1),
        lay: SnowLay.word,
      );
      run(field, 2);
      field.detach(word);
      final slide = field.slides.single;
      expect(slide.fallAt(5), 0);
      expect(slide.tallAt(20), greaterThan(2));
      expect(field.puffs, isNotEmpty);
      run(field, 0.3);
      expect(slide.fallAt(5), greaterThan(10));
      expect(slide.lightAt(20), lessThan(1));
      run(field, 2);
      expect(field.slides, isEmpty);
      expect(field.clumps, isEmpty);
      expect(field.puffs, isEmpty);
    });

    test('a finger ploughs snow ahead of it and pushes flakes away', () {
      final field = fieldOf();
      final cover = ledge(field, const Rect.fromLTWH(50, 200, 300, 1));
      run(field, 60);
      const x = 150.0;
      final ahead = cover.heightAt(x + 32);
      field.touch(1, const Offset(50 + x, 196), brush: false);
      expect(cover.heightAt(x), greaterThan(5));
      field.touch(1, const Offset(50 + x + 6, 196));
      expect(cover.heightAt(x + 6), lessThan(0.5));
      expect(cover.heightAt(x + 32), greaterThan(ahead));
      expect(field.puffs, isNotEmpty);
      final flake = field.flakes.first
        ..alive = true
        ..push = Offset.zero
        ..at = const Offset(300, 500);
      field.touch(1, const Offset(290, 500), brush: false);
      field.step(1 / 60);
      expect(flake.push.dx, greaterThan(0));
      field.lift(1);
    });

    test('rolling makes a ball that grows up to its limit', () {
      final field = fieldOf();
      run(field, 40);
      final ball = rolled(field, 60, length: 80);
      expect(ball.radius, inInclusiveRange(SnowField.minBody, 20));
      final small = ball.radius;
      for (var i = 0; i < 400; i++) {
        field.roll(ball, Offset(i.isEven ? 60 : 200, 795));
      }
      expect(ball.radius, greaterThan(small));
      expect(ball.radius, SnowField.maxRadius);
      expect(ball.at.dy + ball.radius, lessThanOrEqualTo(area.height + 5));
    });

    test('a ball dropped on another becomes a small snowman', () {
      final field = withSnowman();
      final man = field.men.single;
      expect(field.balls, isEmpty);
      expect(man.size, SnowManSize.small);
      expect(man.parts, hasLength(2));
      expect(man.head.at.dy, lessThan(man.parts.first.at.dy - 20));
      expect(man.worn(SnowWear.face), 1);
      expect(man.worn(SnowWear.arms), 1);
      expect(man.worn(SnowWear.scarf), 0);
      expect(man.worn(SnowWear.hat), 0);
    });

    test('every ball more makes the snowman one size bigger', () {
      final field = withSnowman();
      final man = field.men.single;
      double tall() => man.at.dy - man.head.at.dy + man.head.radius;
      var before = tall();
      for (final (size, parts, hat) in [
        (SnowManSize.medium, 2, 0.0),
        (SnowManSize.large, 3, 1.0),
      ]) {
        dropOn(field, man.head.at);
        expect(field.balls, isEmpty);
        expect(field.men.single, same(man));
        expect(man.size, size);
        expect(man.parts, hasLength(parts));
        expect(man.worn(SnowWear.scarf), 1);
        expect(man.worn(SnowWear.hat), hat);
        for (final (i, radius) in size.radii.indexed) {
          expect(man.parts[i].radius, closeTo(radius, 0.3));
        }
        expect(tall(), greaterThan(before + 12));
        before = tall();
      }
      expect(man.melts, isFalse);
      expect(before, lessThan(140));
    });

    test('the face climbs to the new ball instead of blinking', () {
      final field = withSnowman(1);
      final man = field.men.single;
      var last = man.face.at.dy;
      field.balls.add(SnowBall(at: man.head.at.translate(0, -50), radius: 18));
      for (var i = 0; i < 60; i++) {
        field.step(1 / 60);
        expect(man.worn(SnowWear.face), 1);
        expect((man.face.at.dy - last).abs(), lessThan(9), reason: '$i');
        last = man.face.at.dy;
      }
      expect(man.size, SnowManSize.large);
      expect(man.face.at.dy, closeTo(man.head.at.dy, 0.5));
    });

    test('one ball after large and it falls apart and melts away', () {
      final field = withSnowman(2);
      final man = field.men.single;
      final x = man.at.dx;
      final before = field.ground!.heightAt(x);
      dropOn(field, man.head.at, wait: 0.5);
      expect(man.melts, isTrue);
      expect(field.balls, isEmpty);
      expect(field.probe(man.head.at), isNot(isA<GrabMan>()));
      var pieces = 0;
      run(field, 0.7, () => pieces = math.max(pieces, field.clumps.length));
      expect(pieces, greaterThan(20));
      final height = man.at.dy - man.head.at.dy;
      expect(height, lessThan(100));
      run(field, 1.8);
      expect(man.flowed, 1);
      expect(man.head.at.dy, greaterThan(man.at.dy));
      expect(field.ground!.heightAt(x), greaterThan(before + 10));
      expect(field.men, hasLength(1));
      run(field, SnowMan.rest + SnowMan.fade + 0.2);
      expect(field.men, isEmpty);
      run(field, 20);
      expect(field.ground!.heightAt(x), lessThan(before + 3));
      field.balls.add(SnowBall(at: Offset(x, 760), radius: 18));
      run(field, 1);
      dropOn(field, field.balls.single.at);
      expect(field.men.single.size, SnowManSize.small);
    });

    test('a snowball without rolling breaks on a snowman', () {
      final field = withSnowman();
      final man = field.men.single;
      field.balls.add(
        SnowBall(
          at: man.head.at.translate(0, -40),
          radius: SnowField.minRadius,
        ),
      );
      run(field, 0.2);
      expect(field.balls, isEmpty);
      expect(field.clumps, isNotEmpty);
      run(field, 1);
      expect(man.size, SnowManSize.small);
    });

    test('a snowman can be carried, and rolled snow against it is added', () {
      final field = withSnowman();
      final man = field.men.single;
      final grab = field.probe(man.head.at);
      expect(grab, isA<GrabMan>());
      expect(field.grab(grab!, man.head.at), same(man));
      final start = man.head.at;
      for (var i = 1; i <= 10; i++) {
        field.drag(man, start + const Offset(12, -20) * (i * 1.0));
        field.step(1 / 60);
      }
      expect(man.at.dx, closeTo(start.dx + 120, 0.5));
      expect(man.at.dy, lessThan(area.height - 180));
      expect(man.lean, greaterThan(0));
      field.release(man, Offset.zero);
      run(field, 1);
      expect(man.at.dy, closeTo(field.groundAt(man.at.dx), 1));
      final ball = rolled(field, 80);
      field
        ..drag(ball, man.parts.first.at.translate(-20, 0))
        ..release(ball, Offset.zero);
      run(field, 1);
      expect(field.balls, isEmpty);
      expect(man.size, SnowManSize.medium);
    });

    test('snowmen keep apart and there are never more than the limit', () {
      final field = fieldOf();
      run(field, 20);
      for (var i = 0; i < 8; i++) {
        final x = 40.0 + 45 * i;
        field.balls.add(SnowBall(at: Offset(x, 770), radius: 18));
        run(field, 0.4);
        field.balls.add(SnowBall(at: Offset(x, 690), radius: 18));
        run(field, 0.4);
        field.balls.clear();
      }
      expect(field.men, hasLength(SnowField.maxMen));
      run(field, 3);
      final at = [for (final m in field.men) m.at.dx]..sort();
      for (var i = 1; i < at.length; i++) {
        expect(at[i] - at[i - 1], greaterThan(36));
      }
    });

    test('there are never more balls than the limit', () {
      final field = fieldOf();
      run(field, 20);
      for (var i = 0; i < 10; i++) {
        field.grab(const GrabSnow(sideways: false), const Offset(50, 795));
      }
      expect(field.balls, hasLength(SnowField.maxBalls));
    });

    test('a hard throw breaks a ball on the wall, a soft one does not', () {
      for (final (speed, left) in [(2500.0, 0), (500.0, 1)]) {
        final field = fieldOf();
        final ball = SnowBall(at: const Offset(340, 400), radius: 20);
        field.balls.add(ball);
        field.release(ball, Offset(speed, 0));
        run(field, 0.3);
        expect(field.balls, hasLength(left), reason: '$speed');
      }
    });

    test('walking does nothing, a shake drops piles, a hard one snowmen', () {
      final field = withSnowman(2);
      final cover = ledge(field, const Rect.fromLTWH(50, 200, 300, 1));
      cover.fill(1);
      field.jolt(const Offset(3, 2));
      expect(field.gust, Offset.zero);
      final full = cover.fullness;
      var sign = 1.0;
      void shake(double force) {
        sign = -sign;
        field.jolt(Offset(force * sign, 0));
      }

      run(field, 0.25, () => shake(14));
      expect(field.gust.distance, greaterThan(0));
      expect(cover.fullness, lessThan(full));
      expect(field.men, hasLength(1));
      expect(field.balls, isEmpty);
      run(field, 1, () => shake(24));
      expect(field.men, isEmpty);
      expect(field.balls, hasLength(3));
    });
  });

  group('snow on screen', () {
    test('events from the phone turn into a pull', () {
      expect(PhoneShake.read([1, -2.5]), const Offset(1, -2.5));
      expect(PhoneShake.read('x'), Offset.zero);
      expect(PhoneShake.stream, isNull);
    });

    testWidgets('piles on a cover, lets taps through and rolls a ball', (
      tester,
    ) async {
      tester.view.physicalSize = area;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final player = PlayerController(FakeEngine(), recordPlay: (_) async {});
      final eggs = EasterEggController(player: player, registry: const []);
      var taps = 0;
      final child = GlobalKey();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: player),
            ChangeNotifierProvider.value(value: eggs),
          ],
          child: MaterialApp(
            builder: (_, child) => EasterEggLayer(child: child!),
            home: Scaffold(
              body: ListView(
                children: [
                  const SizedBox(height: 100),
                  Center(
                    child: SnowLedge(
                      child: GestureDetector(
                        key: child,
                        onTap: () => taps++,
                        child: Container(
                          width: 300,
                          height: 300,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 1200),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(SnowLedge)), const Size(300, 300));
      final before = child.currentContext;
      eggs.preview(const [SnowPiece()]);
      for (var i = 0; i < 900; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(child.currentContext, same(before));
      final overlay = tester.widget<SnowOverlay>(find.byType(SnowOverlay));
      final field = overlay.field;
      expect(field.piles.single.fullness, greaterThan(0.6));
      expect(field.piles.single.area!.top, closeTo(100, 1));

      await tester.tapAt(const Offset(200, 101));
      await tester.pump(const Duration(milliseconds: 500));
      expect(taps, 1);

      final drag = await tester.startGesture(const Offset(100, 792));
      for (var i = 0; i < 20; i++) {
        await drag.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(field.balls.single.held, isTrue);
      expect(field.balls.single.radius, greaterThan(SnowField.minRadius));
      await drag.up();
      await tester.pump(const Duration(milliseconds: 100));
      expect(field.balls.single.held, isFalse);

      await tester.dragFrom(const Offset(200, 102), const Offset(0, -60));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.getTopLeft(find.byType(SnowLedge)).dy, lessThan(80));

      eggs.stopPreview();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(SnowOverlay), findsNothing);
      expect(field.piles, isEmpty);
      expect(field.piece, isNull);
      expect(child.currentContext, same(before));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      eggs.dispose();
      player.dispose();
    });

    testWidgets('snow under another page neither shows nor catches flakes', (
      tester,
    ) async {
      final player = PlayerController(FakeEngine(), recordPlay: (_) async {});
      final eggs = EasterEggController(player: player, registry: const []);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: player),
            ChangeNotifierProvider.value(value: eggs),
          ],
          child: MaterialApp(
            navigatorKey: navigator,
            builder: (_, child) => EasterEggLayer(child: child!),
            home: const Center(
              child: SnowLedge(child: SizedBox.square(dimension: 200)),
            ),
          ),
        ),
      );
      eggs.preview(const [SnowPiece()]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      final field = tester.widget<SnowOverlay>(find.byType(SnowOverlay)).field;
      final pile = field.piles.single;
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(pile.area, isNotNull);
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const SizedBox.expand()),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(pile.area, isNull);
      await tester.pumpWidget(const SizedBox());
      eggs.dispose();
      player.dispose();
    });

    testWidgets('with animations off the snow lies still and ignores touch', (
      tester,
    ) async {
      final field = SnowField(random: math.Random(1));
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SnowOverlay(
            piece: const SnowPiece(),
            field: field,
            still: true,
          ),
        ),
      );
      final word = ledge(
        field,
        const Rect.fromLTWH(50, 300, 120, 1),
        lay: SnowLay.word,
      )..fill(1);
      word.area = const Rect.fromLTWH(50, 300, 120, 1);
      field.detach(word);
      expect(field.slides, isEmpty);
      expect(field.puffs, isEmpty);
      final before = [for (final f in field.flakes) f.at];
      await tester.pump(const Duration(seconds: 1));
      expect([for (final f in field.flakes) f.at], before);
      expect(field.ground!.fullness, greaterThan(0.5));
      await tester.dragFrom(const Offset(100, 595), const Offset(200, 0));
      expect(field.balls, isEmpty);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a shelf leaves room for snow without moving its cards',
      (tester) async {
        var taps = 0;
        Future<(Rect, Rect)> shelf(double above) async {
          await tester.pumpWidget(
            MaterialApp(
              home: Align(
                child: SizedBox(
                  width: 300,
                  height: 100,
                  child: ShelfScroll(
                    above: above,
                    child: ListView.builder(
                      clipBehavior: Clip.none,
                      scrollDirection: Axis.horizontal,
                      itemCount: 8,
                      itemBuilder: (_, i) => GestureDetector(
                        key: ValueKey(i),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => taps++,
                        child: const SizedBox(width: 90),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          final clip = find.descendant(
            of: find.byType(ShelfScroll),
            matching: find.byType(ClipRect),
          );
          return (
            tester.getRect(find.byKey(const ValueKey(1))),
            above > 0 ? tester.getRect(clip.first) : Rect.zero,
          );
        }

        final (plain, _) = await shelf(0);
        final (card, clip) = await shelf(SnowLedge.room);
        expect(card, plain);
        expect(clip.top, card.top - SnowLedge.room);
        expect(clip.bottom, card.bottom);
        await tester.tap(find.byKey(const ValueKey(1)));
        expect(taps, 1);
        await tester.drag(find.byKey(const ValueKey(1)), const Offset(-120, 0));
        await tester.pump();
        expect(
          tester.getRect(find.byKey(const ValueKey(1))).left,
          lessThan(card.left - 60),
        );
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.linux,
      }),
    );

    testWidgets('a finger carries a snowman, a tap on it goes through', (
      tester,
    ) async {
      tester.view.physicalSize = area;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final field = SnowField(random: math.Random(1));
      var taps = 0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
              ),
              SnowOverlay(piece: const SnowPiece(), field: field),
            ],
          ),
        ),
      );
      Future<void> wait(int frames) async {
        for (var i = 0; i < frames; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }

      field.ground!.fill(1);
      for (final y in const [770.0, 700.0]) {
        field.balls.add(SnowBall(at: Offset(200, y), radius: 18));
        await wait(60);
      }
      final man = field.men.single;
      await tester.tapAt(man.head.at);
      await wait(30);
      expect(taps, 1);
      final before = man.at;
      final drag = await tester.startGesture(man.head.at);
      for (var i = 0; i < 10; i++) {
        await drag.moveBy(const Offset(-10, -8));
        await wait(1);
      }
      expect(man.held, isTrue);
      expect(man.at.dx, lessThan(before.dx - 60));
      expect(man.at.dy, lessThan(before.dy - 40));
      await drag.up();
      await wait(60);
      expect(man.held, isFalse);
      expect(man.at.dy, closeTo(before.dy, 4));
      expect(taps, 1);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });

    for (final kind in const [
      PointerDeviceKind.mouse,
      PointerDeviceKind.touch,
    ]) {
      testWidgets('snow in front of a list is rolled by ${kind.name}', (
        tester,
      ) async {
        final field = SnowField(random: math.Random(1));
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: ScrollConfiguration(
              behavior: const MaterialScrollBehavior().copyWith(
                dragDevices: PointerDeviceKind.values.toSet(),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ListView(
                    controller: scroll,
                    scrollDirection: Axis.horizontal,
                    children: const [SizedBox(width: 3000)],
                  ),
                  SnowOverlay(piece: const SnowPiece(), field: field),
                ],
              ),
            ),
          ),
        );
        field.ground!.fill(1);
        Future<void> pull(double y) async {
          final drag = await tester.startGesture(Offset(500, y), kind: kind);
          for (var i = 0; i < 20; i++) {
            await drag.moveBy(const Offset(-3, 0));
            await tester.pump(const Duration(milliseconds: 16));
          }
          await drag.up();
          await tester.pump(const Duration(milliseconds: 16));
        }

        await pull(592);
        expect(field.balls, hasLength(1));
        expect(scroll.offset, 0);
        await pull(300);
        expect(field.balls, hasLength(1));
        expect(scroll.offset, greaterThan(30));
        await tester.pumpWidget(const SizedBox());
      });
    }

    test('everything paints', () {
      final field = withSnowman();
      final cover = ledge(field, const Rect.fromLTWH(50, 200, 300, 1));
      cover.fill(1);
      field.shed(cover, 0.5);
      field.step(1 / 60);
      void paint(CustomPainter painter, Size size) {
        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), size);
        recorder.endRecording().dispose();
      }

      paint(
        SnowPilePainter(pile: cover, piece: field.piece!),
        const Size(300, 300),
      );
      final word = SnowPile(lay: SnowLay.word, limit: 6)
        ..restOn(90, 32, letters(90, (x) => x < 45 ? 8 : 12))
        ..fill(1);
      paint(
        SnowPilePainter(
          pile: word,
          piece: field.piece!,
          words: const [SnowWord('ba', progress: 1), SnowWord('by')],
          tops: WordTops(const Size(90, 32), Float32List(90), ends: [45, 90]),
        ),
        const Size(90, 32),
      );
      final snow = SnowPainter(field: field, piece: field.piece!);
      paint(snow, area);
      final man = field.men.single;
      for (var i = 0; i < 3; i++) {
        field.balls.add(
          SnowBall(at: man.head.at.translate(0, -60), radius: 18),
        );
        run(field, i == 2 ? 11 : 1.5, () => paint(snow, area));
      }
      expect(field.men, isEmpty);
    });
  });

  group('soft snow', () {
    SnowPile on(double Function(int x) top, {double width = 120}) =>
        SnowPile(lay: SnowLay.word, limit: 5.6)
          ..restOn(width, 32, letters(width, top))
          ..fill(1);

    test('a cover pile hugs the corner and thins out towards the edge', () {
      final pile = SnowPile(lay: SnowLay.cap, limit: 14)
        ..rest(300, radius: 18)
        ..fill(1);
      expect(pile.baseAt(150), 0);
      expect(pile.holds(0.5), isFalse);
      expect(pile.baseAt(3), greaterThan(7));
      expect(pile.heightAt(3), lessThan(pile.heightAt(40) * 0.6));
      for (var i = 1; i < pile.count; i++) {
        final x = i * pile.step;
        if (x < 18 || x > 282) continue;
        expect(
          (pile.height(i) - pile.height(i - 1)).abs(),
          lessThan(1),
          reason: '$x',
        );
      }
    });

    test('word snow lies on the letters, never under their top', () {
      double top(int x) => x < 40 ? 7 : 12;
      final pile = on(top);
      expect(pile.baseAt(20), closeTo(7.5, 0.6));
      expect(pile.baseAt(90), closeTo(12.5, 0.6));
      expect(pile.surfaceAt(20), lessThan(7));
      expect(pile.surfaceAt(90), lessThan(12));
      expect(pile.surfaceAt(90), greaterThan(pile.surfaceAt(20)));
    });

    test('snow bridges a letter opening but not the gap after a word', () {
      const none = double.infinity;
      final pile = on((x) => x >= 80 ? none : (x >= 30 && x < 37 ? 25 : 12));
      expect(pile.holds(33), isTrue);
      expect(pile.baseAt(33), lessThan(20));
      expect(pile.holds(95), isFalse);
      expect(pile.heightAt(95), 0);
    });

    test('a swept edge slumps into a soft slope', () {
      final pile = SnowPile(lay: SnowLay.cap, limit: 14)
        ..rest(300)
        ..fill(1);
      double steepest() {
        var most = 0.0;
        for (var i = 1; i < pile.count; i++) {
          if ((i * pile.step - 150).abs() > 60) continue;
          most = math.max(most, (pile.height(i) - pile.height(i - 1)).abs());
        }
        return most;
      }

      pile.take(150, 12);
      expect(pile.heightAt(150), lessThan(0.5));
      final sharp = steepest();
      for (var i = 0; i < 30; i++) {
        pile.relax(1 / 60);
      }
      expect(steepest(), lessThan(sharp * 0.7));
    });

    testWidgets('the tops of real letters are read once and joined', (
      tester,
    ) async {
      const style = TextStyle(fontSize: 20, height: 1.25);
      const words = [SnowWord('ab'), SnowWord('c ')];
      await tester.runAsync(() async {
        expect(WordTops.joined(words, style, TextScaler.noScaling), isNull);
        for (var i = 0; i < 200; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          if (WordTops.of('c ', style, TextScaler.noScaling) != null) break;
        }
      });
      final tops = WordTops.joined(words, style, TextScaler.noScaling)!;
      const pad = WordTops.pad;
      expect(tops.size.width, closeTo(80 + pad * 2, 0.5));
      expect(tops.ends, [closeTo(pad + 40, 0.5), closeTo(pad + 80, 0.5)]);
      expect(tops.tops[pad + 10], inInclusiveRange(1, 8));
      expect(tops.tops[pad + 50], inInclusiveRange(1, 8));
      expect(tops.tops[pad + 70], double.infinity);
      expect(tops.tops.first, double.infinity);
    });

    testWidgets('the words of coming lines are read ahead in small parts', (
      tester,
    ) async {
      const style = TextStyle(fontSize: 18);
      final words = [for (var i = 0; i < 20; i++) 'word$i '];
      Future<void> part() async {
        WordTops.next();
        final before = WordTops.known;
        for (var i = 0; i < 200 && WordTops.known == before; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      await tester.runAsync(() async {
        final before = WordTops.known;
        WordTops.warm(words, style, TextScaler.noScaling);
        await part();
        expect(WordTops.known, before + WordTops.batch);
        await part();
        expect(WordTops.known, before + 20);
        WordTops.warm(words, style, TextScaler.noScaling);
        await part();
        expect(WordTops.known, before + 20);
      });
      expect(WordTops.of('word19 ', style, TextScaler.noScaling), isNotNull);
    });

    testWidgets('word snow comes back when the egg starts again', (
      tester,
    ) async {
      const style = TextStyle(fontSize: 22);
      final player = PlayerController(FakeEngine(), recordPlay: (_) async {});
      final eggs = EasterEggController(player: player, registry: const []);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: player),
            ChangeNotifierProvider.value(value: eggs),
          ],
          child: MaterialApp(
            builder: (_, child) => EasterEggLayer(child: child!),
            home: Center(
              child: SnowLedge.word(
                style: style,
                words: () => const [SnowWord('snow')],
                child: const Text('snow', style: style),
              ),
            ),
          ),
        ),
      );
      Future<double> snow() async {
        eggs.preview(const [SnowPiece()]);
        for (var i = 0; i < 60; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        final overlay = tester.widget<SnowOverlay>(find.byType(SnowOverlay));
        return overlay.field.piles.single.tallest;
      }

      expect(await snow(), greaterThan(2));
      eggs.stopPreview();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(SnowOverlay), findsNothing);
      expect(await snow(), greaterThan(2));
      await tester.pumpWidget(const SizedBox());
      eggs.dispose();
      player.dispose();
    });
  });

  group('All I Want for Christmas Is You', () {
    final entry = eggRegistry.firstWhere(
      (e) => e.title == 'All I Want for Christmas Is You',
    );
    final snow = entry.pieces.whereType<SnowPiece>().single;
    final moments = entry.pieces.whereType<MomentsPiece>().single;
    final lights = entry.pieces.whereType<GarlandPiece>().single;
    EggMomentState at(int ms) =>
        EggMoments.at(moments, Duration(milliseconds: ms));

    test('snow slows on the long you and stops at "wish for snow"', () {
      double pace(int ms) =>
          SnowOverlayState.paceAt(snow, Duration(milliseconds: ms));
      expect(pace(10000), 1);
      expect(pace(45000), lessThan(0.5));
      expect(pace(60000), 1);
      expect(pace(107500), 0);
      expect(pace(110000), 1);
    });

    test('the bells and the peak knock snow loose, a seek does not', () {
      double knock(int from, int to) => SnowOverlayState.knockBetween(
        snow,
        Duration(milliseconds: from),
        Duration(milliseconds: to),
      );
      expect(knock(165000, 165050), greaterThan(0));
      expect(knock(168800, 168820), greaterThan(0.5));
      expect(knock(168820, 168840), 0);
      expect(knock(10000, 200000), 0);
    });

    test('light snow, then the band, then calm, with a red app between', () {
      expect(at(10000).ambient, lessThan(0.5));
      expect(at(60000).ambient, 1);
      expect(at(240000).ambient, 0);
      expect(at(60000).tint!.dark.r, greaterThan(0.1));
      expect(at(10000).tint, isNull);
    });

    test('the lights come on one after another and go out', () {
      double bulb(int ms, int i) =>
          EggGarland.bulbAt(lights, Duration(milliseconds: ms), i, 10);
      expect(bulb(148000, 0), 0);
      expect(bulb(148700, 0), greaterThan(0.4));
      expect(bulb(148700, 9), 0);
      expect(bulb(152000, 9), greaterThan(0.4));
      expect(bulb(173000, 0), 0);
    });
  });

  group('Last Christmas', () {
    final entry = eggRegistry.firstWhere((e) => e.artists.contains('Wham!'));
    final piece = entry.pieces.whereType<SnowPiece>().single;
    final story = piece.heart!;
    final look = entry.pieces.whereType<LyricStylePiece>().single;
    SnowHeartNews news(int ms) =>
        SnowHeart.read(story, Duration(milliseconds: ms));

    void play(SnowField field, int from, int to) {
      for (var t = from; t <= to; t += 16) {
        field
          ..tell(Duration(milliseconds: t))
          ..step(0.016);
      }
    }

    test('the heart is given, thrown away, then mended in every chorus', () {
      expect(news(10000).given, isFalse);
      for (final (i, s) in const [
        18856,
        36762,
        108028,
        125766,
        196910,
        214761,
      ].indexed) {
        expect(news(s + 3000).broken, isFalse, reason: 'given $s');
        expect(news(s + 8000).broken, isTrue, reason: 'away $s');
        expect(news(s + 16000).broken, isFalse, reason: 'special $s');
        expect(news(s + 16000).stitches, i < 4 ? i + 1 : i + 2);
      }
      expect(news(188000).broken, isTrue);
      expect(news(245000).broken, isTrue);
      expect(news(258000).broken, isFalse);
      expect(story.breaks.length, story.mends.length);
    });

    test('ice at the soul of ice, fire at the fire in his heart', () {
      expect(news(174000).frost, 1);
      expect(news(174000).heat, 0);
      expect(news(182000).heat, 1);
      expect(news(182000).frost, 0);
    });

    test('it falls on time, breaks, and a seek puts it in place', () {
      final field = fieldOf(piece);
      play(field, 18000, 18800);
      expect(field.heart, isNull);
      play(field, 18816, 20000);
      final heart = field.heart!;
      expect(heart.flying, isTrue);
      play(field, 20016, 21600);
      expect(heart.flying, isFalse);
      expect(heart.at.dy, greaterThan(area.height - 40));
      expect(heart.split, closeTo(0, 0.01));
      play(field, 21616, 27500);
      expect(heart.split, greaterThan(0.8));
      play(field, 27516, 36000);
      expect(heart.split, closeTo(0, 0.02));
      expect(heart.stitches, 1);
      field.tell(const Duration(seconds: 200));
      expect(field.heart!.stitches, 5);
      expect(field.heart!.flying, isFalse);
      field.tell(const Duration(seconds: 5));
      expect(field.heart, isNull);
    });

    test('a snowman gets the heart and throws it away', () {
      final field = withSnowman()..piece = piece;
      final man = field.men.single;
      play(field, 36700, 39300);
      final heart = field.heart!;
      expect(heart.wearer, same(man));
      expect(heart.radius, lessThan(SnowHeart.full));
      play(field, 39316, 43600);
      expect(heart.wearer, isNull);
      expect(heart.broken, isTrue);
      play(field, 43616, 50000);
      expect(heart.wearer, isNull);
    });

    test('a finger can carry the heart, pin it and take it back', () {
      final field = fieldOf(piece);
      play(field, 28000, 40000);
      final heart = field.heart!;
      final grab = field.probe(heart.at);
      expect(grab, isA<GrabHeart>());
      final toy = field.grab(grab!, heart.at)!;
      field.drag(toy, const Offset(200, 300));
      run(field, 0.5);
      expect(heart.at, const Offset(200, 300));
      field.drag(toy, const Offset(-90, 2000));
      expect(heart.at.dx, greaterThan(heart.radius));
      expect(heart.at.dy, lessThan(area.height));
      field.release(toy, Offset.zero);
      expect(heart.held, isFalse);

      final snowy = withSnowman()..piece = piece;
      snowy.tell(const Duration(seconds: 35));
      final other = snowy.heart!..loose = 0;
      final man = snowy.men.single;
      snowy
        ..grab(GrabHeart(other), other.at)
        ..drag(other, man.chest.at)
        ..release(other, Offset.zero);
      run(snowy, 0.5);
      expect(other.wearer, same(man));
      snowy.men.clear();
      run(snowy, 2);
      expect(other.wearer, isNull);
      expect(other.at.dy, greaterThan(area.height - 40));
    });

    test('fire melts the snow under the heart', () {
      final field = fieldOf(piece);
      run(field, 20);
      play(field, 177000, 178600);
      final x = field.heart!.at.dx;
      final before = field.ground!.heightAt(x);
      play(field, 178616, 183000);
      expect(field.ground!.heightAt(x), lessThan(before * 0.75));
    });

    test('every state of the heart paints, also without motion', () {
      for (final ms in const [
        20000,
        26000,
        36000,
        38000,
        174000,
        182000,
        188000,
        258000,
      ]) {
        final field = withSnowman()..piece = piece;
        play(field, ms - 1500, ms);
        final recorder = ui.PictureRecorder();
        SnowPainter(field: field, piece: piece).paint(Canvas(recorder), area);
        recorder.endRecording().dispose();
      }
      final still = fieldOf(piece)..settle();
      expect(still.heart!.split, 0);
      expect(still.heart!.free, isTrue);
      expect((fieldOf()..settle()).heart, isNull);
    });

    test('lyrics timed by line are split into words, others are kept', () {
      const line = LyricLine(Duration(seconds: 18), 'I gave you my heart');
      final split = EggLyricFx.lineOf(look, line);
      expect(split.words.map((w) => w.text).join(), line.text);
      expect(split.words.length, 5);
      expect(EggLyricFx.isNeon(look, split.words, 4), isTrue);
      expect(EggLyricFx.lineOf(look, line), same(split));
      const end = Duration(seconds: 22);
      expect(
        EggLyricFx.endOf(look, line, end),
        lessThan(const Duration(seconds: 19)),
      );
      expect(EggLyricFx.lineOf(null, line), same(line));
      expect(EggLyricFx.lineOf(const LyricStylePiece(), line), same(line));
      expect(EggLyricFx.endOf(null, line, end), end);
      const sung = LyricLine(
        Duration(seconds: 18),
        'heart',
        words: [LyricWord(Duration(seconds: 18), 'heart')],
      );
      expect(EggLyricFx.lineOf(look, sung), same(sung));
      expect(EggLyricFx.endOf(look, sung, end), end);
    });
  });
}
