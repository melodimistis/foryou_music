import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/l10n/l10n.dart';
import 'package:foryou_music/widgets/collection_grid.dart';
import 'package:foryou_music/widgets/context_menu.dart';
import 'package:foryou_music/widgets/faded_edges.dart';
import 'package:foryou_music/widgets/fast_scroll_list.dart';
import 'package:foryou_music/widgets/glass_popup.dart';
import 'package:foryou_music/widgets/settings_scaffold.dart';
import 'package:foryou_music/widgets/side_navbar.dart';

const linux = TargetPlatformVariant({TargetPlatform.linux});
const android = TargetPlatformVariant({TargetPlatform.android});

Widget app(Widget home) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

Widget rows(int count, {bool shelf = false}) => Column(
  children: [
    if (shelf)
      Shelf(
        itemCount: 30,
        itemBuilder: (context, i, size) =>
            SizedBox(width: size, child: Text('card $i')),
      ),
    for (var i = 0; i < count; i++) SizedBox(height: 60, child: Text('row $i')),
  ],
);

(double, double) fadeOf(WidgetTester tester, Finder edges) {
  final found = tester.widget<FadedEdges>(edges);
  return (found.start, found.end);
}

void main() {
  final tall = find.byWidgetPredicate(
    (w) => w is FadedEdges && w.axis == Axis.vertical,
  );
  final wide = find.byWidgetPredicate(
    (w) => w is FadedEdges && w.axis == Axis.horizontal,
  );

  Future<void> scroll(WidgetTester tester, Finder edges, double to) async {
    final state = tester.state<ScrollableState>(
      find.descendant(of: edges, matching: find.byType(Scrollable)).first,
    );
    state.position.jumpTo(to < 0 ? state.position.maxScrollExtent : to);
    await tester.pumpAndSettle();
  }

  final places = <String, Widget Function()>{
    'settings': () => SettingsScaffold(title: 'Settings', children: [rows(40)]),
    'long list': () => Scaffold(
      body: FastScrollList(
        itemCount: 60,
        labelOf: (i) => '$i',
        itemBuilder: (context, i) =>
            SizedBox(height: 60, child: Text('row $i')),
      ),
    ),
    'popup': () => Center(
      child: SizedBox(
        height: 420,
        width: 420,
        child: GlassPopup(title: 'Popup', flush: true, child: rows(40)),
      ),
    ),
    'sidebar': () => Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        height: 320,
        child: Material(
          child: SideNavbar(
            currentIndex: 0,
            onSelect: (_) {},
            onYoruTap: () {},
            onSettingsTap: () {},
          ),
        ),
      ),
    ),
    'menu': () => Center(
      child: MediaQuery(
        data: const MediaQueryData(size: Size(600, 200)),
        child: SizedBox(
          width: 600,
          height: 200,
          child: MenuOverlay(
            position: const Offset(300, 10),
            actions: [
              for (var i = 0; i < 12; i++)
                MenuAction('action $i', Icons.add, () {}),
            ],
          ),
        ),
      ),
    ),
  };

  for (final MapEntry(key: name, value: build) in places.entries) {
    testWidgets('$name: edges fade only towards hidden content', (
      tester,
    ) async {
      await tester.pumpWidget(app(build()));
      await tester.pumpAndSettle();
      final reach = name == 'menu' ? 24.0 : 40.0;
      expect(fadeOf(tester, tall), (0.0, reach));
      await scroll(tester, tall, 50);
      expect(fadeOf(tester, tall), (reach, reach));
      await scroll(tester, tall, -1);
      expect(fadeOf(tester, tall), (reach, 0.0));
      expect(tester.takeException(), isNull);
    }, variant: linux);

    testWidgets('$name: phones keep the plain list', (tester) async {
      await tester.pumpWidget(app(build()));
      await tester.pumpAndSettle();
      expect(find.byType(FadedEdges), findsNothing);
    }, variant: android);
  }

  testWidgets('a shelf fades sideways up to the edge of the page', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(SettingsScaffold(title: 'Shelf', children: [rows(40, shelf: true)])),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('card 0')).dx, 24);
    expect(tester.getRect(wide).left, 0);
    expect(tester.getRect(wide).right, 800);
    expect(fadeOf(tester, wide), (0.0, 40.0));
    await scroll(tester, wide, 300);
    expect(fadeOf(tester, wide), (40.0, 40.0));
    expect(fadeOf(tester, tall), (0.0, 40.0));
    await scroll(tester, wide, -1);
    expect(fadeOf(tester, wide), (40.0, 0.0));
    expect(tester.getTopRight(find.text('card 29')).dx, lessThanOrEqualTo(776));
  }, variant: linux);

  testWidgets('a list that fits does not fade', (tester) async {
    await tester.pumpWidget(
      app(SettingsScaffold(title: 'Short', children: [rows(3)])),
    );
    await tester.pumpAndSettle();
    expect(fadeOf(tester, tall), (0.0, 0.0));
  }, variant: linux);
}
