import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/widgets/cover_art.dart';
import 'package:foryou_music/widgets/cover_flight.dart';

void main() {
  const frame = Duration(milliseconds: 16);
  final nav = GlobalKey<NavigatorState>();
  final scroll = ScrollController();
  tearDownAll(scroll.dispose);

  final flying = find.byWidgetPredicate(
    (w) =>
        w is FittedBox &&
        w.child is CoverArt &&
        (w.child! as CoverArt).radius == 0,
  );
  Finder coverOf(String place) => find.descendant(
    of: find.byKey(ValueKey(place), skipOffstage: false),
    matching: find.byType(CoverArt),
  );
  final onCard = coverOf('card 3');
  final onPage = coverOf('page');

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: _Cards(scroll: scroll),
      ),
    );
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('card 3')));
    await tester.pump();
  }

  Future<void> back(WidgetTester tester) async {
    nav.currentState!.pop();
    await tester.pump();
  }

  Future<List<Rect>> watch(WidgetTester tester) async {
    final seen = <Rect>[];
    for (var i = 0; i < 40; i++) {
      await tester.pump(frame);
      expect(flying.evaluate().length, lessThan(2));
      if (flying.evaluate().isNotEmpty) seen.add(tester.getRect(flying));
    }
    return seen;
  }

  testWidgets('the cover flies from its card to the page and home again', (
    tester,
  ) async {
    await start(tester);
    final card = tester.getRect(onCard);
    expect(find.byType(Hero), findsNothing);
    await open(tester);
    expect(find.byType(Hero, skipOffstage: false), findsNWidgets(2));

    final there = await watch(tester);
    expect(flying, findsNothing);
    final page = tester.getRect(onPage);
    expect(page.width, 200);
    expect(there.length, inInclusiveRange(18, 26));
    expect(there.first.width, inExclusiveRange(80, 110));
    expect((there.last.topLeft - page.topLeft).distance, lessThan(2));
    for (var i = 1; i < there.length; i++) {
      expect(there[i].width, greaterThanOrEqualTo(there[i - 1].width));
    }

    await back(tester);
    final home = await watch(tester);
    expect(home.length, inInclusiveRange(14, 22));
    expect((home.last.topLeft - card.topLeft).distance, lessThan(4));
    for (var i = 1; i < home.length; i++) {
      expect(home[i].width, lessThanOrEqualTo(home[i - 1].width));
    }
    expect(tester.getRect(onCard), card);
    expect(onPage, findsNothing);
  });

  testWidgets('pressing back mid flight turns it around without a jump', (
    tester,
  ) async {
    await start(tester);
    await open(tester);
    for (var i = 0; i < 5; i++) {
      await tester.pump(frame);
    }
    final earlier = tester.getRect(flying);
    await tester.pump(frame);
    final caught = tester.getRect(flying);
    final pace = (caught.center - earlier.center).distance;
    await back(tester);
    expect(tester.getRect(flying), caught);
    await tester.pump(frame);
    expect(
      (tester.getRect(flying).center - caught.center).distance,
      lessThan(pace * 1.5),
    );
    await tester.pumpAndSettle();
    expect(flying, findsNothing);
    expect(tester.getSize(onCard), const Size.square(80));

    await open(tester);
    expect(await watch(tester), isNotEmpty);
    expect(tester.getSize(onPage).width, 200);
  });

  testWidgets('a cover that was scrolled away does not fly back', (
    tester,
  ) async {
    for (final (offset, flies) in [
      (60.0, true),
      (100.0, false),
      (400.0, false),
    ]) {
      await start(tester);
      await open(tester);
      await tester.pumpAndSettle();
      scroll.jumpTo(offset);
      await tester.pump();
      await back(tester);
      await tester.pump(frame);
      expect(flying, flies ? findsOneWidget : findsNothing, reason: '$offset');
      expect(onCard, flies ? findsNothing : findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.getSize(onCard), const Size.square(80));
      expect(onCard.hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a card on a hidden tab is not flown to nor left empty', (
    tester,
  ) async {
    await start(tester);
    await open(tester);
    await tester.pumpAndSettle();
    final cards = tester.state<_CardsState>(
      find.byType(_Cards, skipOffstage: false),
    );
    cards.show(false);
    await tester.pump();
    await back(tester);
    expect(await watch(tester), isEmpty);
    expect(onCard.hitTestable(), findsNothing);
    cards.show(true);
    await tester.pumpAndSettle();
    expect(onCard.hitTestable(), findsOneWidget);
    expect(tester.getSize(onCard), const Size.square(80));
  });

  testWidgets('a card that is gone is not flown to', (tester) async {
    await start(tester);
    await open(tester);
    await tester.pumpAndSettle();
    tester
        .state<_CardsState>(find.byType(_Cards, skipOffstage: false))
        .remove(3);
    await tester.pump();
    await back(tester);
    expect(await watch(tester), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a card that now shows something else is not flown to', (
    tester,
  ) async {
    await start(tester);
    await open(tester);
    await tester.pumpAndSettle();
    tester
        .state<_CardsState>(find.byType(_Cards, skipOffstage: false))
        .swap(3, 4);
    await tester.pump();
    await back(tester);
    await tester.pump(frame);
    expect(flying, findsNothing);
    expect(onCard, findsOneWidget);
    expect(await watch(tester), isEmpty);
    expect(tester.getSize(onCard), const Size.square(80));
  });

  testWidgets('a page opened without a card shows its cover as usual', (
    tester,
  ) async {
    await start(tester);
    CoverFlight.open(
      nav.currentContext!,
      null,
      (_) => _Page(coverKey: 'cover 3', flight: null, scroll: scroll),
    );
    await tester.pump();
    expect(await watch(tester), isEmpty);
    expect(find.byType(Hero), findsNothing);
    expect(tester.getSize(onPage).width, 200);
  });

  testWidgets('with animations removed the page is simply there', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await start(tester);
    await open(tester);
    expect((await watch(tester)).length, lessThan(3));
    expect(tester.getSize(onPage).width, 200);
    await back(tester);
    expect((await watch(tester)).length, lessThan(3));
    expect(tester.getSize(onCard), const Size.square(80));
  });
}

class _Cards extends StatefulWidget {
  const _Cards({required this.scroll});

  final ScrollController scroll;

  @override
  State<_Cards> createState() => _CardsState();
}

class _CardsState extends State<_Cards> {
  final _ids = [for (var i = 0; i < 8; i++) i];
  final _covers = [for (var i = 0; i < 8; i++) 'cover $i'];
  bool _first = true;

  void show(bool first) => setState(() => _first = first);

  void remove(int id) => setState(() => _ids.remove(id));

  void swap(int a, int b) => setState(() {
    final kept = _covers[a];
    _covers[a] = _covers[b];
    _covers[b] = kept;
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _first ? 0 : 1,
      children: [
        Wrap(
          children: [
            for (final id in _ids)
              CoverTakeoff(
                key: ValueKey('card $id'),
                cover: CoverArt(coverKey: _covers[id], size: 80, radius: 8),
                builder: (context, flight, cover) => GestureDetector(
                  onTap: () => CoverFlight.open(
                    context,
                    flight,
                    (_) => _Page(
                      coverKey: 'cover $id',
                      flight: flight,
                      scroll: widget.scroll,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(100),
                    child: cover,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(),
      ],
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page({
    required this.coverKey,
    required this.flight,
    required this.scroll,
  });

  final String coverKey;
  final CoverFlight? flight;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(
      controller: scroll,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: CoverLanding(
            key: const ValueKey('page'),
            flight: flight,
            cover: CoverArt(coverKey: coverKey, size: 200, radius: 12),
          ),
        ),
        const SizedBox(height: 3000),
      ],
    ),
  );
}
