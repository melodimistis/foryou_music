import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/app/motion.dart';
import 'package:foryou_music/easter_eggs/easter_egg_controller.dart';
import 'package:foryou_music/easter_eggs/samples.dart';
import 'package:foryou_music/easter_eggs/stickers.dart';
import 'package:foryou_music/l10n/l10n.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/pages/music_player.dart';
import 'package:foryou_music/providers/collections_controller.dart';
import 'package:foryou_music/providers/notice_controller.dart';
import 'package:foryou_music/providers/player_controller.dart';
import 'package:foryou_music/providers/settings_controller.dart';
import 'package:foryou_music/providers/yoru_controller.dart';
import 'package:foryou_music/services/lyrics/lyrics_service.dart';
import 'package:foryou_music/widgets/bottom_navbar.dart';
import 'package:foryou_music/widgets/cover_art.dart';
import 'package:foryou_music/widgets/cover_swipe.dart';
import 'package:foryou_music/widgets/mini_shell.dart';
import 'package:foryou_music/widgets/player_morph.dart';
import 'package:foryou_music/widgets/tips.dart';
import 'package:hive_ce/hive.dart';
import 'package:provider/provider.dart';

import 'fakes/fake_engine.dart';
import 'fakes/fake_stage.dart';
import 'fakes/temp_dir.dart';

const upright = Size(400, 860);
const sideways = Size(860, 400);

const lrc = '''
[00:05.00]Paper boats along the gutter
[00:10.00]Drifting slowly to the sea
[00:15.00]Every light is getting smaller
''';

class Finger {
  Finger._(this.tester, this._touch);

  final WidgetTester tester;
  final TestGesture _touch;
  Duration _now = Duration.zero;

  static Future<Finger> on(
    WidgetTester tester,
    Offset at, {
    PointerDeviceKind kind = PointerDeviceKind.touch,
  }) async {
    final finger = Finger._(tester, await tester.startGesture(at, kind: kind));
    await tester.pump(const Duration(milliseconds: 16));
    return finger;
  }

  Future<void> by(double dx, double dy, {int steps = 8}) async {
    for (var i = 0; i < steps; i++) {
      _now += const Duration(milliseconds: 16);
      await _touch.moveBy(Offset(dx / steps, dy / steps), timeStamp: _now);
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> rest() => tester.pump(const Duration(milliseconds: 120));

  Future<void> up() async {
    await _touch.up(timeStamp: _now);
    await tester.pump();
  }
}

class PaintCounter extends CustomPainter {
  int count = 0;

  @override
  void paint(Canvas canvas, Size size) => count++;

  @override
  bool shouldRepaint(PaintCounter oldDelegate) => false;
}

void main() {
  late Directory dir;
  late FakeEngine engine;
  late PlayerController player;
  late CollectionsController collections;
  late YoruController yoru;
  late NoticeController notices;
  SettingsController? settings;
  final taps = <String>[];

  final page = find.byType(MusicPlayerPage);
  final pill = find.byType(DockPill);

  Widget dock() => BottomNavbar(
    currentIndex: 0,
    onTap: (i) => taps.add('tab $i'),
    onSearchTap: () => taps.add('search'),
  );

  Widget rows({void Function(BuildContext context)? onRow}) => ListView.builder(
    itemExtent: 60,
    itemCount: 60,
    itemBuilder: (context, i) => TextButton(
      onPressed: () {
        taps.add('row $i');
        onRow?.call(context);
      },
      child: Text('Row $i'),
    ),
  );

  Future<void> open(
    WidgetTester tester, {
    Widget? home,
    Size size = upright,
    bool still = false,
    bool hints = false,
    EasterEggController Function(PlayerController player)? eggs,
    int songs = 4,
    int from = 0,
  }) async {
    taps.clear();
    await tester.runAsync(() async {
      dir = tempDir('foryou_swipe');
      Hive.init(dir.path);
      collections = await CollectionsController.open();
      yoru = await YoruController.create();
      settings = hints ? await SettingsController.open() : null;
      await settings?.settleOnboarding(existingUser: true);
    });
    notices = NoticeController();
    engine = FakeEngine();
    player = PlayerController(engine, recordPlay: (_) async {});
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final show = eggs?.call(player);
    if (show != null) addTearDown(show.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: player),
          ChangeNotifierProvider.value(value: collections),
          ChangeNotifierProvider.value(value: yoru),
          ChangeNotifierProvider.value(value: notices),
          ChangeNotifierProvider<SettingsController?>.value(value: settings),
          Provider.value(value: LyricsService(embedded: (_) async => lrc)),
          if (show != null) ChangeNotifierProvider.value(value: show),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: child!,
          ),
          home:
              home ??
              Scaffold(
                extendBody: true,
                bottomNavigationBar: dock(),
                body: rows(),
              ),
        ),
      ),
    );
    await player.playQueue([
      for (var i = 0; i < songs; i++) song('$i'),
    ], startIndex: from);
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    var closed = false;
    Hive.close().then((_) => closed = true);
    while (!closed) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.runAsync(() async => dir.deleteSync(recursive: true));
  }

  Rect window(WidgetTester tester) => tester
      .state<PlayerMorphState>(find.byType(PlayerMorph))
      .window(tester.view.physicalSize)
      .outerRect;

  NavigatorState navigator(WidgetTester tester) =>
      tester.state(find.byType(Navigator).first);

  Future<void> openByTap(WidgetTester tester) async {
    await tester.tap(find.text('Lagu ${player.current!.id}').hitTestable());
    await tester.pumpAndSettle();
    expect(window(tester), Offset.zero & tester.view.physicalSize);
  }

  Rect cover(WidgetTester tester, String id) => tester.getRect(
    find.descendant(
      of: find.byKey(ValueKey((id == 'before' ? -1 : 1, id))),
      matching: find.byType(FramedCover),
    ),
  );

  double shift(WidgetTester tester) =>
      tester.state<CoverSwipeState>(find.byType(CoverSwipe)).offset;

  Offset middle(WidgetTester tester) =>
      tester.getCenter(find.byType(CoverSwipe));

  group('the pill and the Player', () {
    testWidgets('it grows out of the pill along with the finger', (
      tester,
    ) async {
      await open(tester);
      final at = tester.getRect(pill);
      final finger = await Finger.on(tester, at.center);
      expect(page, findsNothing);
      await finger.by(0, -40);
      expect(page, findsOneWidget);
      expect(navigator(tester).canPop(), isFalse);
      final start = window(tester);
      expect(start.top, lessThan(at.top));

      await finger.by(0, -60);
      expect(window(tester).top, closeTo(start.top - 60, 1.5));
      expect(window(tester).left, lessThan(at.left));
      expect(window(tester).right, greaterThan(at.right));
      expect(window(tester).bottom, greaterThan(at.bottom));
      await finger.by(0, 30);
      expect(window(tester).top, closeTo(start.top - 30, 1.5));

      await finger.rest();
      await finger.up();
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      expect(find.byType(PlayerMorph), findsNothing);
      expect(tester.getRect(pill), at);
      await tester.tap(find.text('Libraries').hitTestable());
      await tester.tap(find.byIcon(Icons.fast_forward_rounded).hitTestable());
      await tester.pumpAndSettle();
      expect(taps, ['tab 2']);
      expect(player.current!.id, '1');
      await close(tester);
    });

    testWidgets('let go far enough it opens, as the same page', (tester) async {
      await open(tester);
      final finger = await Finger.on(tester, tester.getCenter(pill));
      await finger.by(0, -240);
      final state = tester.state(page);
      final let = window(tester).top;
      await finger.rest();
      await finger.up();
      expect(tester.state(page), same(state));
      expect(navigator(tester).canPop(), isTrue);

      var last = let;
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final top = window(tester).top;
        expect(top, lessThanOrEqualTo(last));
        expect(last - top, lessThan(90));
        last = top;
      }
      expect(last, 0);
      await tester.pumpAndSettle();
      expect(page, findsOneWidget);
      expect(find.byType(BottomNavbar), findsNothing);
      await close(tester);
    });

    testWidgets('a flick decides by its direction', (tester) async {
      await open(tester);
      final up = await Finger.on(tester, tester.getCenter(pill));
      await up.by(0, -70, steps: 3);
      await up.up();
      await tester.pumpAndSettle();
      expect(navigator(tester).canPop(), isTrue);

      final down = await Finger.on(tester, const Offset(200, 60));
      await down.by(0, 70, steps: 3);
      await down.up();
      await tester.pumpAndSettle();
      expect(page, findsNothing);

      final change = await Finger.on(tester, tester.getCenter(pill));
      await change.by(0, -300);
      await change.by(0, 60, steps: 3);
      await change.up();
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      expect(navigator(tester).canPop(), isFalse);
      await close(tester);
    });

    testWidgets('it can be caught on its way and turned around', (
      tester,
    ) async {
      await open(tester);
      final first = await Finger.on(tester, tester.getCenter(pill));
      await first.by(0, -240);
      await first.up();
      await tester.pump(const Duration(milliseconds: 90));
      final caught = window(tester);
      expect(caught.top, greaterThan(40));

      final second = await Finger.on(tester, caught.center);
      final held = window(tester).top;
      await second.rest();
      expect(window(tester).top, held);
      await second.by(0, 40);
      final start = window(tester).top;
      await second.by(0, 80);
      expect(window(tester).top, closeTo(start + 80, 1.5));
      await second.by(0, 100);
      await second.rest();
      await second.up();
      await tester.pump(const Duration(milliseconds: 60));

      final third = await Finger.on(tester, window(tester).center);
      await third.by(0, -60, steps: 3);
      await third.up();
      await tester.pumpAndSettle();
      expect(window(tester).top, 0);
      expect(page, findsOneWidget);
      await close(tester);
    });

    testWidgets('a pull that springs back can be caught too', (tester) async {
      await open(tester);
      final first = await Finger.on(tester, tester.getCenter(pill));
      await first.by(0, -130);
      await first.rest();
      await first.up();
      await tester.pump(const Duration(milliseconds: 50));
      final second = await Finger.on(tester, tester.getCenter(pill));
      final start = window(tester).top;
      await second.by(0, -220);
      expect(window(tester).top, lessThan(start - 150));
      await second.rest();
      await second.up();
      await tester.pumpAndSettle();
      expect(navigator(tester).canPop(), isTrue);
      expect(page, findsOneWidget);
      await close(tester);
    });

    testWidgets('pulled down it follows, stays or goes back to the pill', (
      tester,
    ) async {
      await open(tester);
      await openByTap(tester);
      final finger = await Finger.on(tester, const Offset(200, 60));
      await finger.by(0, 40);
      final start = window(tester).top;
      await finger.by(0, 70);
      expect(window(tester).top, closeTo(start + 70, 1.5));
      expect(find.byType(BottomNavbar), findsOneWidget);
      await finger.rest();
      await finger.up();
      await tester.pumpAndSettle();
      expect(window(tester).top, 0);
      expect(find.byType(BottomNavbar), findsNothing);

      final again = await Finger.on(tester, const Offset(200, 60));
      await again.by(0, 220);
      await again.rest();
      await again.up();
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      expect(navigator(tester).canPop(), isFalse);
      await openByTap(tester);
      await close(tester);
    });

    testWidgets('the page below works while the Player lands', (tester) async {
      await open(tester);
      await openByTap(tester);
      Future<void> letGo() async {
        final finger = await Finger.on(tester, const Offset(200, 60));
        await finger.by(0, 300);
        await finger.rest();
        await finger.up();
        await tester.pump(const Duration(milliseconds: 60));
        expect(page, findsOneWidget);
      }

      await letGo();
      await tester.tap(find.text('Row 1'));
      expect(taps, ['row 1']);
      await tester.pumpAndSettle();
      expect(page, findsNothing);

      await openByTap(tester);
      await letGo();
      final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
      final scroller = await Finger.on(tester, const Offset(200, 160));
      await scroller.by(0, -60);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final before = list.position.pixels;
      expect(before, greaterThan(0));
      await scroller.by(0, -50);
      expect(list.position.pixels, closeTo(before + 50, 1));
      await scroller.rest();
      await scroller.up();
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      expect(navigator(tester).canPop(), isFalse);
      await close(tester);
    });

    testWidgets('a page opened while the Player lands stays on top', (
      tester,
    ) async {
      await open(
        tester,
        home: Scaffold(
          extendBody: true,
          bottomNavigationBar: dock(),
          body: rows(
            onRow: (context) => pushMotion<void>(
              context,
              ScreenMotion.detail,
              (_) => const Scaffold(body: Text('Album')),
            ),
          ),
        ),
      );
      await openByTap(tester);
      final finger = await Finger.on(tester, const Offset(200, 60));
      await finger.by(0, 300);
      await finger.rest();
      await finger.up();
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tap(find.text('Row 1'));
      await tester.pumpAndSettle();
      expect(find.text('Album'), findsOneWidget);
      expect(find.byType(MusicPlayerPage, skipOffstage: false), findsNothing);
      navigator(tester).pop();
      await tester.pumpAndSettle();
      expect(find.text('Row 1'), findsOneWidget);
      expect(navigator(tester).canPop(), isFalse);
      await openByTap(tester);
      await close(tester);
    });

    testWidgets('back turns it around from where it is', (tester) async {
      await open(tester);
      await tester.tap(find.text('Lagu 0'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final top = window(tester).top;
      expect(top, inInclusiveRange(20, 600));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(window(tester).top, closeTo(top, 25));
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      await close(tester);
    });

    testWidgets('tapping the pill twice only opens it', (tester) async {
      await open(tester, from: 2);
      final at = tester.getCenter(find.text('Lagu 2'));
      for (final (x, wait) in [
        (at.dx, 30),
        (at.dx, 60),
        (120.0, 100),
        (200.0, 160),
        (280.0, 220),
      ]) {
        await tester.tapAt(at);
        await tester.pump();
        await tester.pump(Duration(milliseconds: wait));
        await tester.tapAt(Offset(x, at.dy));
        await tester.pumpAndSettle();
        expect(player.current!.id, '2');
        expect(player.isPlaying, isTrue);
        expect(page, findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(page, findsNothing);
      }
      await close(tester);
    });

    testWidgets('a touch without a move lets it go on', (tester) async {
      await open(tester);
      for (final wait in [40, 90, 200]) {
        await openByTap(tester);
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(Duration(milliseconds: wait));
        final down = await Finger.on(tester, const Offset(200, 60));
        await down.by(0, 200);
        await down.rest();
        final from = window(tester).top;
        await down.up();
        await tester.pumpAndSettle();
        expect(page, findsNothing, reason: '$from');
      }

      await openByTap(tester);
      final finger = await Finger.on(tester, const Offset(200, 60));
      await finger.by(0, 200);
      await finger.rest();
      await finger.up();
      await tester.pump(const Duration(milliseconds: 40));
      final closing = window(tester);
      expect(closing.top, inInclusiveRange(150, 500));
      await tester.tapAt(closing.center);
      await tester.pumpAndSettle();
      expect(page, findsNothing);

      await openByTap(tester);
      final flick = await Finger.on(tester, const Offset(200, 60));
      await flick.by(0, 60, steps: 3);
      await flick.up();
      await tester.pump(const Duration(milliseconds: 16));
      final back = await Finger.on(tester, window(tester).center);
      expect(window(tester).top, inInclusiveRange(60, 135));
      await back.by(0, -200);
      expect(window(tester).top, 0);
      await back.rest();
      await back.up();
      await tester.pumpAndSettle();
      expect(page, findsOneWidget);
      await close(tester);
    });

    testWidgets('taken away at once it leaves the pill in its place', (
      tester,
    ) async {
      await open(tester);
      final at = tester.getRect(pill);
      final tab = tester.getRect(find.text('Libraries'));
      await openByTap(tester);
      navigator(tester).removeRoute(ModalRoute.of(tester.element(page))!);
      await tester.pumpAndSettle();
      expect(tester.getRect(pill), at);
      expect(tester.getRect(find.text('Libraries')), tab);
      final shown = tester.widget<Opacity>(
        find.descendant(of: pill, matching: find.byType(Opacity)).first,
      );
      expect(shown.opacity, 1);
      await close(tester);
    });

    testWidgets('moving it does not repaint the page below', (tester) async {
      final below = PaintCounter();
      await open(
        tester,
        home: Scaffold(
          extendBody: true,
          bottomNavigationBar: dock(),
          body: CustomPaint(painter: below, child: const SizedBox.expand()),
        ),
      );
      final up = await Finger.on(tester, tester.getCenter(pill));
      await up.by(0, -40);
      var painted = below.count;
      await up.by(0, -300, steps: 20);
      expect(below.count, painted);
      await up.up();
      await tester.pumpAndSettle();

      final down = await Finger.on(tester, const Offset(200, 60));
      await down.by(0, 40);
      painted = below.count;
      await down.by(0, 500, steps: 20);
      expect(below.count, painted);
      await down.up();
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      await close(tester);
    });

    testWidgets('a mouse does not pull the pill', (tester) async {
      await open(tester);
      final mouse = await Finger.on(
        tester,
        tester.getCenter(pill),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.by(0, -200);
      expect(page, findsNothing);
      await mouse.up();
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      await close(tester);
    });

    testWidgets('the pill on a detail page takes the Player back', (
      tester,
    ) async {
      await open(tester);
      pushMotion<void>(
        tester.element(pill),
        ScreenMotion.detail,
        (_) => Scaffold(
          extendBody: true,
          bottomNavigationBar: dock(),
          body: const Text('Album'),
        ),
      );
      await tester.pumpAndSettle();
      final at = tester.getRect(pill);
      final finger = await Finger.on(tester, at.center);
      await finger.by(0, -240);
      await finger.up();
      await tester.pumpAndSettle();
      expect(window(tester).top, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Album'), findsOneWidget);
      expect(tester.getRect(pill), at);
      await close(tester);
    });

    testWidgets('without a pill it comes up from below', (tester) async {
      await open(
        tester,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => MusicPlayerPage.open(context),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      expect(window(tester).top, greaterThan(upright.height - 10));
      await tester.pumpAndSettle();
      expect(window(tester).top, 0);
      final finger = await Finger.on(tester, const Offset(200, 60));
      await finger.by(0, 260);
      await finger.rest();
      await finger.up();
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      await close(tester);
    });

    testWidgets('sideways the slim pill does the same', (tester) async {
      await open(
        tester,
        size: sideways,
        home: Scaffold(
          extendBody: true,
          bottomNavigationBar: const MiniPill(),
          body: rows(),
        ),
      );
      final at = tester.getRect(pill);
      final finger = await Finger.on(tester, at.center);
      await finger.by(0, -40);
      final start = window(tester).top;
      await finger.by(0, -80);
      expect(window(tester).top, closeTo(start - 80, 1.5));
      await finger.by(0, -60);
      await finger.rest();
      await finger.up();
      await tester.pumpAndSettle();
      expect(window(tester), Offset.zero & sideways);

      final swipe = await Finger.on(tester, middle(tester));
      await swipe.by(-160, 0);
      await swipe.rest();
      await swipe.up();
      await tester.pumpAndSettle();
      expect(player.current!.id, '1');

      await tester.tap(find.byTooltip('Queue').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(QueueList), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      expect(tester.getRect(pill), at);
      await close(tester);
    });

    testWidgets('with animations removed it follows, then jumps', (
      tester,
    ) async {
      await open(tester, still: true);
      await tester.tap(find.text('Lagu 0'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(window(tester).top, 0);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(page, findsNothing);

      final finger = await Finger.on(tester, tester.getCenter(pill));
      await finger.by(0, -40);
      final start = window(tester).top;
      await finger.by(0, -160);
      expect(window(tester).top, closeTo(start - 160, 1.5));
      await finger.up();
      await tester.pump(const Duration(milliseconds: 16));
      expect(window(tester).top, 0);

      final swipe = await Finger.on(tester, middle(tester));
      await swipe.by(-180, 0);
      await swipe.up();
      expect(player.current!.id, '1');
      expect(shift(tester), 0);
      await close(tester);
    });

    testWidgets('each opening teaches one swipe, a peek teaches none', (
      tester,
    ) async {
      await open(tester, hints: true);
      Future<String?> hint() async {
        await tester.pump(Tip.delay);
        await tester.pump();
        final shown = notices.current;
        if (shown != null) notices.dismiss(shown.id);
        return shown?.message;
      }

      final peek = await Finger.on(tester, tester.getCenter(pill));
      await peek.by(0, -120);
      await peek.rest();
      await peek.up();
      await tester.pumpAndSettle();
      expect(await hint(), isNull);
      expect(settings!.tipSeen(Tip.closePlayer.name), isFalse);

      for (final text in [
        Tip.closePlayer.touch(Language.english),
        Tip.swipeCover.touch(Language.english),
        null,
      ]) {
        await openByTap(tester);
        expect(await hint(), text);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      await close(tester);
    });

    testWidgets('its cover starts at the small one and grows', (tester) async {
      await open(tester);
      final small = tester.getRect(find.byType(PillCover));
      await openByTap(tester);
      final big = tester.getRect(find.byType(FramedCover));
      final finger = await Finger.on(tester, const Offset(200, 60));
      await finger.by(0, 40);
      Rect now() => tester.getRect(find.byType(FramedCover));
      var last = now();
      expect(last.width, lessThan(big.width));
      for (var i = 0; i < 8; i++) {
        await finger.by(0, 70, steps: 2);
        final at = now();
        expect(at.width, lessThan(last.width));
        expect(at.top, greaterThan(last.top));
        expect(at.width, closeTo(at.height, 0.5));
        last = at;
      }
      final t = tester
          .state<PlayerMorphState>(find.byType(PlayerMorph))
          .progress
          .value;
      expect(last.left, closeTo(lerpDouble(small.left, big.left, t)!, 1));
      expect(last.width, closeTo(lerpDouble(small.width, big.width, t)!, 1));
      await finger.up();
      await tester.pumpAndSettle();
      await close(tester);
    });
  });

  group('the cover', () {
    testWidgets('left is the next song, right the one before', (tester) async {
      await open(tester, from: 1);
      await openByTap(tester);
      final rest = tester.getRect(find.byType(FramedCover));

      final left = await Finger.on(tester, middle(tester));
      await left.by(-40, 0);
      final start = shift(tester);
      await left.by(-90, 0);
      expect(shift(tester), closeTo(start - 90, 0.5));
      expect(find.byType(FramedCover), findsNWidgets(3));
      expect(cover(tester, '2').left, greaterThan(rest.right - 130));
      expect(cover(tester, '2').width, rest.width);
      expect(player.current!.id, '1');
      await left.by(-40, 0);
      await left.rest();
      final let = shift(tester);
      final incoming = cover(tester, '2');
      await left.up();
      expect(player.current!.id, '2');
      expect(shift(tester), greaterThan(0));
      expect(shift(tester) - let, closeTo(rest.width + CoverSwipe.gap, 0.5));
      expect(
        tester
            .getRect(
              find.descendant(
                of: find.byKey(const ValueKey('current')),
                matching: find.byType(FramedCover),
              ),
            )
            .left,
        closeTo(incoming.left, 0.5),
      );
      await tester.pumpAndSettle();
      expect(shift(tester), 0);
      expect(find.byType(FramedCover), findsOneWidget);
      expect(tester.getRect(find.byType(FramedCover)), rest);

      engine.emitPosition(const Duration(seconds: 40));
      await tester.pump();
      final right = await Finger.on(tester, middle(tester));
      await right.by(170, 0);
      await right.rest();
      await right.up();
      expect(player.current!.id, '1');
      expect(engine.seeks, isEmpty);
      await tester.pumpAndSettle();

      engine.emitPosition(const Duration(seconds: 40));
      await tester.pump();
      await tester.tap(find.byTooltip('Previous').hitTestable());
      await tester.pumpAndSettle();
      expect(player.current!.id, '1');
      expect(engine.seeks, [Duration.zero]);
      await close(tester);
    });

    testWidgets('a short pull goes back, a flick is enough', (tester) async {
      await open(tester, from: 1);
      await openByTap(tester);
      final short = await Finger.on(tester, middle(tester));
      await short.by(-90, 0);
      await short.rest();
      await short.up();
      await tester.pumpAndSettle();
      expect(player.current!.id, '1');
      expect(shift(tester), 0);

      final flick = await Finger.on(tester, middle(tester));
      await flick.by(-60, 0, steps: 3);
      await flick.up();
      await tester.pumpAndSettle();
      expect(player.current!.id, '2');

      final change = await Finger.on(tester, middle(tester));
      await change.by(-150, 0);
      await change.by(50, 0, steps: 3);
      await change.up();
      await tester.pumpAndSettle();
      expect(player.current!.id, '2');
      await close(tester);
    });

    testWidgets('it is held back at both ends of the queue', (tester) async {
      await open(tester, songs: 2);
      await openByTap(tester);
      final first = await Finger.on(tester, middle(tester));
      await first.by(200, 0);
      expect(shift(tester), inInclusiveRange(20, 100));
      await first.up();
      await tester.pumpAndSettle();
      expect(player.current!.id, '0');
      expect(engine.loaded.length, 1);

      await player.next();
      await tester.pumpAndSettle();
      final last = await Finger.on(tester, middle(tester));
      await last.by(-200, 0, steps: 4);
      expect(shift(tester), inInclusiveRange(-100, -20));
      await last.up();
      await tester.pumpAndSettle();
      expect(player.current!.id, '1');
      expect(shift(tester), 0);

      player.cycleRepeat();
      await tester.pumpAndSettle();
      expect(player.repeat, RepeatMode.all);
      final around = await Finger.on(tester, middle(tester));
      await around.by(-180, 0);
      await around.rest();
      await around.up();
      expect(player.current!.id, '0');
      expect(find.byKey(const ValueKey((-1, '1'))), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(FramedCover), findsOneWidget);
      await close(tester);
    });

    testWidgets('quick swipes each turn one song', (tester) async {
      await open(tester, songs: 6);
      await openByTap(tester);
      for (var i = 1; i <= 4; i++) {
        final flick = await Finger.on(tester, middle(tester));
        await flick.by(-70, 0, steps: 3);
        await flick.up();
        expect(player.current!.id, '$i');
        await tester.pump(const Duration(milliseconds: 60));
        expect(shift(tester), greaterThan(0));
      }
      final back = await Finger.on(tester, middle(tester));
      await back.by(70, 0, steps: 3);
      await back.up();
      expect(player.current!.id, '3');
      await tester.pumpAndSettle();
      expect(shift(tester), 0);
      expect(find.byType(FramedCover), findsOneWidget);
      await close(tester);
    });

    testWidgets('touching a moving cover holds it, letting go lets it land', (
      tester,
    ) async {
      await open(tester);
      await openByTap(tester);
      final swipe = await Finger.on(tester, middle(tester));
      await swipe.by(-170, 0);
      await swipe.up();
      await tester.pump(const Duration(milliseconds: 60));
      final touch = await Finger.on(tester, middle(tester));
      final held = shift(tester);
      expect(held, greaterThan(20));
      await touch.rest();
      expect(shift(tester), held);
      await touch.up();
      await tester.pumpAndSettle();
      expect(shift(tester), 0);
      expect(player.current!.id, '1');
      await close(tester);
    });

    testWidgets('a mouse and open lyrics leave the song alone', (tester) async {
      await open(tester);
      await openByTap(tester);
      final mouse = await Finger.on(
        tester,
        middle(tester),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.by(-200, 0);
      expect(shift(tester), 0);
      await mouse.up();
      await tester.pumpAndSettle();

      final lyrics = Provider.of<LyricsService>(
        tester.element(page),
        listen: false,
      );
      await tester.runAsync(() => lyrics.load(player.current!));
      await tester.tap(find.byTooltip('Lyrics').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(CoverSwipe), findsNothing);
      final swipe = await Finger.on(tester, const Offset(200, 400));
      await swipe.by(-200, 0);
      await swipe.up();
      await tester.pumpAndSettle();
      expect(player.current!.id, '0');

      final down = await Finger.on(tester, const Offset(200, 40));
      await down.by(0, 260);
      await down.rest();
      await down.up();
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      await close(tester);
    });

    testWidgets('in a room the cover waits for the answer', (tester) async {
      await open(tester);
      await openByTap(tester);
      final there = [lent('Harbour'), lent('Paper Moon'), lent('Slow Train')];
      final stage = FakeStage(there, remote: true);
      addTearDown(stage.dispose);
      player.enter(stage);
      await tester.pumpAndSettle();
      final rest = tester.getRect(find.byType(FramedCover));
      final span = rest.width + CoverSwipe.gap;

      Future<void> swipe(double dx) async {
        final finger = await Finger.on(tester, middle(tester));
        await finger.by(dx, 0);
        await finger.rest();
        await finger.up();
      }

      await swipe(-170);
      expect(stage.calls, ['next']);
      expect(player.current!.title, 'Harbour');
      await tester.pump(const Duration(milliseconds: 400));
      expect(shift(tester), closeTo(-span, 3));
      stage.show(there.sublist(1));
      await tester.pump();
      expect(player.current!.title, 'Paper Moon');
      expect(shift(tester), closeTo(0, 3));
      await tester.pumpAndSettle();
      expect(shift(tester), 0);
      expect(find.byType(FramedCover), findsOneWidget);
      expect(tester.getRect(find.byType(FramedCover)), rest);

      await swipe(-170);
      expect(stage.calls, ['next', 'next']);
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pumpAndSettle();
      expect(player.current!.title, 'Paper Moon');
      expect(shift(tester), 0);
      expect(find.byType(FramedCover), findsOneWidget);
      stage.show(there.sublist(2));
      await tester.pumpAndSettle();
      expect(player.current!.title, 'Slow Train');
      expect(shift(tester), 0);

      await swipe(170);
      await tester.pumpAndSettle();
      expect(stage.calls, ['next', 'next']);
      expect(shift(tester), 0);
      await close(tester);
    });

    testWidgets('a quick answer meets the cover on its way', (tester) async {
      await open(tester);
      await openByTap(tester);
      final there = [lent('Harbour'), lent('Paper Moon'), lent('Slow Train')];
      final stage = FakeStage(there, remote: true);
      addTearDown(stage.dispose);
      player.enter(stage);
      await tester.pumpAndSettle();
      final finger = await Finger.on(tester, middle(tester));
      await finger.by(-170, 0);
      await finger.rest();
      await finger.up();
      await tester.pump(const Duration(milliseconds: 60));
      final before = cover(tester, 'room:Paper Moon');
      stage.show(there.sublist(1));
      await tester.pump();
      final landed = tester.getRect(
        find.descendant(
          of: find.byKey(const ValueKey('current')),
          matching: find.byType(FramedCover),
        ),
      );
      expect((landed.left - before.left).abs(), lessThan(30));
      expect(shift(tester), greaterThan(0));
      await tester.pumpAndSettle();
      expect(shift(tester), 0);
      expect(stage.calls, ['next']);
      await close(tester);
    });

    testWidgets("a guest cannot turn someone else's song", (tester) async {
      await open(tester);
      await openByTap(tester);
      final stage = FakeStage(
        [lent('Harbour'), lent('Paper Moon')],
        remote: true,
        mayLead: false,
      );
      addTearDown(stage.dispose);
      player.enter(stage);
      await tester.pumpAndSettle();
      final rest = tester.getRect(find.byType(FramedCover));
      final finger = await Finger.on(tester, middle(tester));
      await finger.by(-240, 0);
      expect(shift(tester).abs(), lessThan(rest.width * 0.5));
      await finger.up();
      await tester.pumpAndSettle();
      expect(stage.calls, isEmpty);
      expect(shift(tester), 0);
      expect(player.current!.title, 'Harbour');
      await close(tester);
    });

    testWidgets('stickers step aside while something moves', (tester) async {
      await open(
        tester,
        eggs: (player) =>
            EasterEggController(player: player, registry: const []),
      );
      await tester.tap(find.text('Lagu 0'));
      await tester.pumpAndSettle();
      Provider.of<EasterEggController>(
        tester.element(page),
        listen: false,
      ).preview([EggSamples.heartStickers]);
      Future<void> wait([int ms = 900]) async {
        for (var i = 0; i < ms ~/ 50; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      await wait();
      double seen() => tester
          .widget<AnimatedOpacity>(
            find.descendant(
              of: find.byType(EggStickerStage),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity;
      expect(find.byType(CoverStickerView), findsWidgets);
      expect(seen(), 1);

      Offset sticker() => tester.getCenter(
        find.descendant(
          of: find.byType(CoverStickerView).first,
          matching: find.byType(RawGestureDetector),
        ),
      );
      for (final way in const [Offset(0, 120), Offset(90, 0)]) {
        final before = sticker();
        final drag = await Finger.on(tester, before);
        await drag.by(way.dx, way.dy);
        expect(window(tester).top, 0);
        expect(shift(tester), 0);
        expect((sticker() - before - way).distance, lessThan(8));
        await drag.rest();
        await drag.up();
        await wait(300);
      }

      final swipe = await Finger.on(tester, middle(tester));
      await swipe.by(-60, 0);
      expect(seen(), 0);
      await swipe.rest();
      await swipe.up();
      await wait();
      expect(seen(), 1);

      final pull = await Finger.on(tester, const Offset(200, 40));
      await pull.by(0, 60);
      expect(seen(), 0);
      await pull.rest();
      await pull.up();
      await wait();
      expect(seen(), 1);
      expect(player.current!.id, '0');
      await close(tester);
    });
  });

  test('going back skips the three seconds, the button does not', () async {
    final engine = FakeEngine();
    final player = PlayerController(engine, recordPlay: (_) async {});
    final songs = <Song>[song('a'), song('b'), song('c')];
    expect(player.nextSong, isNull);
    expect(player.previousSong, isNull);
    await player.playQueue(songs, startIndex: 1);
    expect(player.previousSong!.id, 'a');
    expect(player.nextSong!.id, 'c');
    engine.emitPosition(const Duration(seconds: 20));
    await Future<void>.delayed(Duration.zero);
    await player.previous();
    expect(player.current!.id, 'b');
    engine.emitPosition(const Duration(seconds: 20));
    await Future<void>.delayed(Duration.zero);
    await player.skipBack();
    expect(player.current!.id, 'a');
    expect(player.previousSong, isNull);
    await player.skipBack();
    expect(player.current!.id, 'a');
    expect(engine.loaded.length, 2);
    await player.playQueue(songs, startIndex: 2);
    expect(player.nextSong, isNull);
    player.cycleRepeat();
    expect(player.nextSong!.id, 'a');
    player.dispose();
  });
}
