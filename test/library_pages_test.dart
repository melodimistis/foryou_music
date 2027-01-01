import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/desktop_windows/player_window.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/pages/album.dart';
import 'package:foryou_music/pages/artist.dart';
import 'package:foryou_music/pages/commitment.dart';
import 'package:foryou_music/pages/home.dart';
import 'package:foryou_music/pages/libraries.dart';
import 'package:foryou_music/pages/main_wrapper.dart';
import 'package:foryou_music/pages/music_player.dart';
import 'package:foryou_music/services/lyrics/lyrics_service.dart';
import 'package:foryou_music/pages/playlist.dart';
import 'package:foryou_music/providers/collections_controller.dart';
import 'package:foryou_music/providers/library_controller.dart';
import 'package:foryou_music/widgets/collection_grid.dart';
import 'package:foryou_music/widgets/collection_view.dart';
import 'package:foryou_music/widgets/cover_art.dart';
import 'package:foryou_music/widgets/faded_edges.dart';
import 'package:foryou_music/widgets/side_navbar.dart';
import 'package:foryou_music/widgets/song_swipe.dart';
import 'package:foryou_music/providers/notice_controller.dart';
import 'package:foryou_music/providers/player_controller.dart';
import 'package:foryou_music/providers/settings_controller.dart';
import 'package:foryou_music/providers/shell_controller.dart';
import 'package:foryou_music/providers/yoru_controller.dart';
import 'package:foryou_music/services/library_repository.dart';
import 'package:foryou_music/widgets/bottom_navbar.dart';
import 'package:foryou_music/widgets/notice/notice_layer.dart';
import 'package:foryou_music/widgets/media_row.dart';
import 'package:foryou_music/widgets/search_start.dart';
import 'package:foryou_music/widgets/search_view.dart';
import 'package:foryou_music/widgets/tips.dart';
import 'package:foryou_music/widgets/top_navbar.dart';
import 'package:hive_ce/hive.dart';
import 'package:provider/provider.dart';

import 'fakes/fake_engine.dart';
import 'fakes/temp_dir.dart';

Song track(String id, int n, {String artist = 'LANY'}) => Song(
  id: id,
  title: 'A rather long song title number $n that will not fit',
  artist: artist,
  album: 'Malibu Nights',
  albumArtist: 'LANY',
  genre: 'Indie, Pop',
  year: 2018,
  trackNumber: n,
  durationMs: 200000 + n,
  uri: 'file:///m/$id.mp3',
  sourceId: 's',
);

void main() {
  late Directory hiveDir;
  late LibraryController library;
  late PlayerController player;
  late YoruController yoru;
  late CollectionsController collections;

  Future<void> closeHive(WidgetTester tester) async {
    var closed = false;
    Hive.close().then((_) => closed = true);
    for (var i = 0; !closed; i++) {
      if (i > 500) fail('Hive did not close');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
  }

  Future<void> setUpLibrary(WidgetTester tester) async {
    await closeHive(tester);
    await tester.runAsync(() async {
      hiveDir = tempDir('foryou_pages');
      Hive.init(hiveDir.path);
      final repo = await LibraryRepository.open();
      await repo.putSongs([
        for (var i = 1; i <= 12; i++) track('t$i', i),
        track('x', 13, artist: 'Someone Else'),
      ]);
      library = LibraryController(repo);
      yoru = await YoruController.create();
      collections = await CollectionsController.open();
      await yoru.markIntroSeen();
    });
    player = PlayerController(FakeEngine(), recordPlay: (_) async {});
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
  }

  Future<void> tearDownLibrary(WidgetTester tester) async {
    await closeHive(tester);
    await tester.runAsync(() async => hiveDir.deleteSync(recursive: true));
    tester.view.reset();
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    await tester.pumpAndSettle();
  }

  Future<void> switchView(WidgetTester tester, String label) async {
    await tester.tap(find.byIcon(Icons.expand_more_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Future<void> waitNoticeGone(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
  }

  Widget app(Widget home) => MultiProvider(
    providers: [
      Provider.value(value: LyricsService(embedded: (_) async => null)),
      ChangeNotifierProvider.value(value: yoru),
      ChangeNotifierProvider.value(value: library),
      ChangeNotifierProvider.value(value: collections),
      ChangeNotifierProvider(create: (_) => ShellController()),
      ChangeNotifierProvider(create: (_) => NoticeController()),
      ChangeNotifierProvider.value(value: player),
    ],
    child: MaterialApp(
      home: home,
      builder: (context, child) => NoticeLayer(child: child!),
    ),
  );

  testWidgets('hub opens lists, chips switch, details open', (tester) async {
    await setUpLibrary(tester);
    final view = ValueNotifier<LibraryView?>(null);
    await tester.pumpWidget(app(Scaffold(body: LibrariesPage(view: view))));

    expect(find.text('Anything?'), findsOneWidget);
    await tester.tap(find.text('Albums'));
    await tester.pumpAndSettle();
    expect(view.value, LibraryView.albums);
    expect(find.byKey(const ValueKey('yoruLine')), findsOneWidget);
    expect(find.text('Malibu Nights'), findsOneWidget);

    await tester.tap(find.text('Malibu Nights'));
    await tester.pumpAndSettle();
    expect(find.byType(AlbumPage), findsOneWidget);
    expect(find.text('Indie - 2018'), findsOneWidget);

    await tester.tap(find.textContaining('number 3 '));
    await tester.pump();
    expect(player.current?.id, 't3');

    await tester.scrollUntilVisible(find.text('Someone Else'), 200);
    expect(find.text('Someone Else'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();
    await switchView(tester, 'Artists');
    expect(find.text('Indie & Pop'), findsWidgets);

    await tester.tap(find.text('LANY'));
    await tester.pumpAndSettle();
    expect(find.byType(ArtistPage), findsOneWidget);
    expect(find.text('Indie & Pop · 12 songs'), findsOneWidget);
    expect(find.text('Top Songs'), findsOneWidget);
    expect(find.text('See all 12'), findsOneWidget);

    await tester.tap(find.byTooltip('Shuffle'));
    await tester.pump();
    expect(player.shuffle, isTrue);
    expect(player.current?.artist, 'LANY');

    await tester.drag(find.text('Top Songs'), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See all 12'));
    await tester.pumpAndSettle();
    expect(find.byType(ArtistSongsPage), findsOneWidget);
    await tester.tap(
      find.byIcon(Icons.arrow_back_ios_new_rounded).hitTestable().first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(ArtistPage), findsOneWidget);

    await tester.tap(
      find.byIcon(Icons.arrow_back_ios_new_rounded).hitTestable().first,
    );
    await tester.pumpAndSettle();
    view.value = null;
    await tester.pumpAndSettle();
    expect(find.text('Anything?'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    view.dispose();
    await tearDownLibrary(tester);
  });

  testWidgets('back and re-tapping Libraries return from a list to the hub', (
    tester,
  ) async {
    await setUpLibrary(tester);
    await tester.pumpWidget(app(const MainWrapper()));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.library_music_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Songs'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('yoruLine')), findsOneWidget);

    final yoruLine = find.byKey(const ValueKey('yoruLine')).hitTestable();
    final chip = find.text('Songs').hitTestable();
    await tester.drag(find.byType(MediaRow).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(chip, findsNothing);
    expect(yoruLine, findsNothing);
    await tester.drag(find.byType(MediaRow).at(3), const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(chip, findsOneWidget);
    expect(yoruLine, findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Anything?'), findsOneWidget);

    await tester.tap(find.text('Artists').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.library_music_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Anything?'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.search_rounded).last);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      find.text('Type to find your rhythm...').hitTestable(),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('a list slides in over the hub and leaves the way it came', (
    tester,
  ) async {
    await setUpLibrary(tester);
    tester.view.physicalSize = const Size(400, 460);
    final view = ValueNotifier<LibraryView?>(null);
    await tester.pumpWidget(app(Scaffold(body: LibrariesPage(view: view))));
    await settle(tester);
    final hub = find.byType(ShelfHeading).first;
    final list = find.byTooltip('Back');
    await tester.drag(hub, const Offset(0, -120));
    await tester.pumpAndSettle();
    final rest = tester.getTopLeft(hub);

    Future<List<double>> show(LibraryView? next) async {
      view.value = next;
      await tester.pump();
      final steps = <double>[];
      for (var i = 0; i < 26; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        steps.add(list.evaluate().isEmpty ? 400 : tester.getTopLeft(list).dx);
      }
      return steps;
    }

    final there = await show(LibraryView.albums);
    expect(there.first, inExclusiveRange(60, 100));
    expect(there.last, lessThan(16));
    expect(tester.hasRunningAnimations, isFalse);
    for (var i = 1; i < there.length; i++) {
      expect(there[i], lessThanOrEqualTo(there[i - 1]));
    }
    expect(find.byType(ShelfHeading), findsNothing);
    final home = await show(null);
    expect(home.first, inExclusiveRange(there.last, 40));
    expect(home.last, 400);
    for (var i = 1; i < home.length; i++) {
      expect(home[i], greaterThanOrEqualTo(home[i - 1]));
    }
    expect(tester.getTopLeft(hub), rest);

    view.value = LibraryView.songs;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 128));
    final caught = tester.getTopLeft(list).dx;
    expect(caught, inExclusiveRange(10, 60));
    view.value = null;
    await tester.pump();
    expect(tester.getTopLeft(list).dx, caught);
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getTopLeft(list).dx, inExclusiveRange(caught, caught + 20));
    await tester.pumpAndSettle();
    expect(list, findsNothing);
    expect(tester.getTopLeft(hub), rest);

    await tester.pumpWidget(const SizedBox());
    view.dispose();
    await tearDownLibrary(tester);
  });

  testWidgets('switching lists fades the content, back and more stay', (
    tester,
  ) async {
    await setUpLibrary(tester);
    final view = ValueNotifier<LibraryView?>(LibraryView.songs);
    await tester.pumpWidget(app(Scaffold(body: LibrariesPage(view: view))));
    await settle(tester);
    final buttons = [find.byTooltip('Back'), find.byTooltip('More').first];
    final places = [for (final b in buttons) tester.getRect(b)];
    double seen(String title) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.text(title),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    view.value = LibraryView.albums;
    await tester.pump();
    expect(seen('Songs'), 1);
    await tester.pump(const Duration(milliseconds: 32));
    expect(seen('Songs'), inExclusiveRange(0, 1));
    expect(find.text('Albums'), findsNothing);
    expect([for (final b in buttons) tester.getRect(b)], places);
    await tester.pump(const Duration(milliseconds: 48));
    await tester.pump(const Duration(milliseconds: 32));
    expect(find.text('Songs'), findsNothing);
    expect(seen('Albums'), inExclusiveRange(0, 1));
    expect([for (final b in buttons) tester.getRect(b)], places);
    await tester.pumpAndSettle();
    expect(seen('Albums'), 1);
    expect(find.text('Malibu Nights'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    view.dispose();
    await tearDownLibrary(tester);
  });

  for (final wide in [false, true]) {
    final kind = wide ? 'desktop' : 'phone';
    testWidgets('$kind: tabs glide towards the chosen one, the menu stays', (
      tester,
    ) async {
      await setUpLibrary(tester);
      if (wide) tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpWidget(app(const MainWrapper()));
      await settle(tester);
      final menu = find.byType(wide ? SideNavbar : BottomNavbar);
      final home = find.byType(HomePage);
      final libraries = find.byType(LibrariesPage);
      final start = tester.getTopLeft(home);
      final menuPlace = tester.getRect(menu);
      double away(Finder page) {
        final moved = tester.getTopLeft(page) - start;
        expect(wide ? moved.dx : moved.dy, 0);
        return wide ? moved.dy : moved.dx;
      }

      for (final (label, icon, from, to, side) in [
        ('Libraries', Icons.library_music_rounded, home, libraries, 1),
        ('Home', Icons.home_rounded, libraries, home, -1),
      ]) {
        await tester.tap(
          find.descendant(
            of: menu,
            matching: wide ? find.text(label) : find.byIcon(icon),
          ),
        );
        await tester.pump();
        expect(away(from), 0);
        await tester.pump(const Duration(milliseconds: 32));
        expect(away(from) * side, lessThan(0));
        expect(to, findsNothing);
        await tester.pump(const Duration(milliseconds: 48));
        await tester.pump(const Duration(milliseconds: 16));
        expect(from, findsNothing);
        expect(away(to) * side, inExclusiveRange(0, 16));
        expect(tester.getTopLeft(menu), menuPlace.topLeft);
        await tester.pump(const Duration(milliseconds: 160));
        expect(away(to), 0);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(const SizedBox());
      await tearDownLibrary(tester);
    });
  }

  testWidgets('phone: the dark behind Search and the menu fades', (
    tester,
  ) async {
    await setUpLibrary(tester);
    await tester.pumpWidget(app(const MainWrapper()));
    await settle(tester);
    final veil = find.byWidgetPredicate(
      (w) =>
          w is AnimatedOpacity &&
          w.child is GestureDetector &&
          (w.child! as GestureDetector).child is BackdropFilter,
    );
    double dark() => tester
        .widget<FadeTransition>(
          find.descendant(of: veil, matching: find.byType(FadeTransition)),
        )
        .opacity
        .value;
    const low = Alignment(0, 0.6);
    final page = find.byType(HomePage);

    expect(dark(), 0);
    expect(page.hitTestable(at: low), findsOneWidget);
    for (final button in [
      find.byIcon(Icons.search_rounded).last,
      find.byIcon(Icons.more_vert_rounded).first,
    ]) {
      await tester.tap(button);
      await tester.pump();
      expect(dark(), 0);
      expect(page.hitTestable(at: low), findsNothing);
      await tester.pump(const Duration(milliseconds: 80));
      expect(dark(), inExclusiveRange(0, 1));
      await settle(tester);
      expect(dark(), 1);

      await tester.tapAt(const Offset(200, 600));
      await tester.pump();
      expect(dark(), 1);
      expect(page.hitTestable(at: low), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 80));
      expect(dark(), inExclusiveRange(0, 1));
      await settle(tester);
      expect(dark(), 0);
    }

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  final flying = find.byElementPredicate((e) {
    final box = e.widget;
    if (box is! FittedBox) return false;
    final cover = box.child;
    return cover is CoverArt &&
        cover.radius == 0 &&
        e.findAncestorWidgetOfExactType<ArtistPage>() == null;
  });

  for (final wide in [false, true]) {
    testWidgets('${wide ? 'desktop' : 'phone'}: every card sends its cover', (
      tester,
    ) async {
      await setUpLibrary(tester);
      late SettingsController settings;
      await tester.runAsync(() async {
        settings = await SettingsController.open();
        await collections.toggleFavourite('t1');
        await collections.createPlaylist('Mine', songIds: ['t2', 't5']);
        await settings.rememberSearch('album:${library.albums.single.id}');
        await settings.rememberSearch('artist:${library.artists.first.id}');
        for (final tip in Tip.values) {
          await settings.markTipSeen(tip.name);
        }
      });
      tester.view.physicalSize = Size(wide ? 1440 : 400, 2200);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: settings,
          child: app(const MainWrapper()),
        ),
      );
      await settle(tester);

      Finder within(Type page, String text) => find
          .descendant(of: find.byType(page), matching: find.text(text))
          .hitTestable();
      Future<void> menu(String label, IconData icon) async {
        await tester.tap(
          wide
              ? find.descendant(
                  of: find.byType(SideNavbar),
                  matching: find.text(label),
                )
              : find.descendant(
                  of: find.byType(BottomNavbar),
                  matching: find.byIcon(icon),
                ),
        );
        await settle(tester);
      }

      Future<Rect> trip(String place, Finder card) async {
        await tester.tap(card);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(flying, findsOneWidget, reason: place);
        await settle(tester);
        expect(find.byType(CollectionView), findsOneWidget, reason: place);
        expect(flying, findsNothing, reason: place);
        await tester.tap(
          find.byIcon(Icons.arrow_back_ios_new_rounded).hitTestable().last,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(flying, findsOneWidget, reason: '$place, back');
        var last = tester.getRect(flying);
        for (var i = 0; i < 20 && flying.evaluate().isNotEmpty; i++) {
          last = tester.getRect(flying);
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(flying, findsNothing, reason: '$place, back');
        await settle(tester);
        return last;
      }

      for (final name in ['Favourites', 'Mine', 'Malibu Nights']) {
        await trip('Home $name', within(HomePage, name).first);
      }
      await menu('Libraries', Icons.library_music_rounded);
      for (final name in ['Favourites', 'Mine']) {
        await trip('hub $name', within(LibrariesPage, name).last);
      }
      await tester.tap(within(LibrariesPage, 'Albums'));
      await settle(tester);
      await trip('Albums', within(LibrariesPage, 'Malibu Nights'));
      await tester.tap(find.byTooltip('Back').hitTestable());
      await settle(tester);
      await tester.tap(within(LibrariesPage, 'Playlists').first);
      await settle(tester);
      for (final name in ['Favourites', 'Mine']) {
        await trip('Playlists $name', within(LibrariesPage, name));
      }
      await tester.tap(find.byTooltip('Back').hitTestable());
      await settle(tester);
      await tester.tap(within(LibrariesPage, 'LANY'));
      await settle(tester);
      await trip('artist', within(ArtistPage, 'Malibu Nights'));
      await tester.binding.handlePopRoute();
      await settle(tester);

      await menu('Search', Icons.search_rounded);
      final recent = find.widgetWithText(SearchRow, 'Malibu Nights');
      expect(
        tester.getTopLeft(recent).dy,
        greaterThan(tester.getTopLeft(find.byType(SearchRow).first).dy),
      );
      final landed = await trip('recent', recent.hitTestable());
      expect(
        tester.getTopLeft(recent).dy,
        tester.getTopLeft(find.byType(SearchRow).first).dy,
      );
      final cover = find.descendant(
        of: recent,
        matching: find.byType(CoverArt),
      );
      expect((landed.center - tester.getCenter(cover)).distance, lessThan(8));
      await tester.enterText(find.byType(TextField).hitTestable(), 'malibu');
      await settle(tester);
      await trip(
        'result',
        find.widgetWithText(SearchRow, 'Malibu Nights').hitTestable(),
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tearDownLibrary(tester);
    });
  }

  testWidgets('leaving an album for another tab sends no cover', (
    tester,
  ) async {
    await setUpLibrary(tester);
    await tester.pumpWidget(app(const MainWrapper()));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.library_music_rounded));
    await settle(tester);
    await tester.tap(find.text('Albums').hitTestable().first);
    await settle(tester);
    final card = find.descendant(
      of: find.byType(LibrariesPage),
      matching: find.byType(CoverArt),
    );
    final place = tester.getRect(card);
    await tester.tap(find.text('Malibu Nights').hitTestable());
    await settle(tester);
    expect(find.byType(AlbumPage), findsOneWidget);

    await tester.tap(find.byIcon(Icons.home_rounded).hitTestable());
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(flying, findsNothing);
    }
    await settle(tester);
    expect(find.byType(AlbumPage), findsNothing);
    await tester.tap(find.byIcon(Icons.library_music_rounded));
    await settle(tester);
    expect(tester.getRect(card), place);

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('hub shortcuts, card grids with sort, wide album table', (
    tester,
  ) async {
    await setUpLibrary(tester);
    final view = ValueNotifier<LibraryView?>(null);
    await tester.pumpWidget(app(Scaffold(body: LibrariesPage(view: view))));
    await settle(tester);
    expect(find.byType(ShelfHeading), findsWidgets);
    expect(find.text('0 playlists'), findsOneWidget);

    await tester.tap(find.text('Favourites').first);
    await settle(tester);
    expect(find.byType(FavouritesPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
    await settle(tester);
    expect(view.value, LibraryView.playlists);
    expect(find.byType(NewCollectionCard), findsOneWidget);

    view.value = LibraryView.albums;
    await settle(tester);
    expect(find.byType(CollectionCard), findsOneWidget);
    expect(find.textContaining('Sort by'), findsNothing);
    await tester.tap(find.byTooltip('More').first);
    await settle(tester);
    expect(find.text('Shuffle all'), findsOneWidget);
    await tester.tap(find.text('Sort by: Name'));
    await settle(tester);
    await tester.tap(find.text('Year'));
    await settle(tester);
    await tester.tap(find.byTooltip('More').first);
    await settle(tester);
    expect(find.text('Sort by: Year'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);

    tester.view.physicalSize = const Size(1000, 900);
    await tester.tap(find.text('Malibu Nights'));
    await settle(tester);
    expect(find.text('Plays'), findsOneWidget);
    expect(find.text('13 songs'), findsOneWidget);
    expect(find.text('43 mins'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('star an album, make a playlist from it, edit and delete it', (
    tester,
  ) async {
    await setUpLibrary(tester);
    final view = ValueNotifier<LibraryView?>(LibraryView.albums);
    await tester.pumpWidget(app(Scaffold(body: LibrariesPage(view: view))));
    await tester.pump();
    await tester.tap(find.text('Malibu Nights'));
    await settle(tester);

    await tester.tap(find.byIcon(Icons.star_outline_rounded));
    await settle(tester);
    expect(collections.favouriteIds.length, 13);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add_rounded));
    await settle(tester);
    await tester.tap(find.text('New playlist'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Sad Playlist');
    await tester.tap(find.text('Create'));
    await settle(tester);
    expect(collections.playlists.single.songIds.length, 13);
    expect(find.text('Added 13 songs to "Sad Playlist"'), findsOneWidget);
    await waitNoticeGone(tester);

    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await settle(tester);
    await switchView(tester, 'Playlists');
    await settle(tester);
    expect(find.text('Favourites'), findsOneWidget);
    expect(find.text('13 songs'), findsNWidgets(2));
    expect(find.byType(NewCollectionCard), findsOneWidget);
    await tester.tap(find.text('Sad Playlist'));
    await settle(tester);
    expect(find.byType(PlaylistPage), findsOneWidget);
    expect(find.text('LANY, Someone Else'), findsOneWidget);

    await tester.drag(find.textContaining('number 1 '), const Offset(-500, 0));
    await settle(tester);
    expect(collections.playlists.single.songIds, isNot(contains('t1')));
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(collections.playlists.single.songIds.first, 't1');

    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await settle(tester);
    await tester.tap(find.text('Rename'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Gamon');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Gamon'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await settle(tester);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(collections.playlists, isEmpty);
    expect(find.byType(PlaylistPage), findsNothing);

    await tester.tap(find.text('Favourites'));
    await settle(tester);
    await tester.drag(find.textContaining('number 2 '), const Offset(-500, 0));
    await settle(tester);
    expect(collections.isFavourite('t2'), isFalse);

    await tester.pumpWidget(const SizedBox());
    view.dispose();
    await tearDownLibrary(tester);
  });

  testWidgets('dock follows into detail pages, not into About/Legal', (
    tester,
  ) async {
    await setUpLibrary(tester);
    await tester.pumpWidget(app(const MainWrapper()));
    await tester.pumpAndSettle();
    expect(find.byType(BottomNavbar), findsOneWidget);

    await tester.tap(find.byIcon(Icons.library_music_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Albums'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Malibu Nights'));
    await tester.pumpAndSettle();
    expect(find.byType(AlbumPage), findsOneWidget);
    expect(find.byType(BottomNavbar), findsOneWidget);

    await tester.tap(find.textContaining('number 2 '));
    await tester.pumpAndSettle();
    expect(
      find.text('A rather long song title number 2 that will not fit'),
      findsWidgets,
    );

    await tester.tap(find.byIcon(Icons.home_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(AlbumPage), findsNothing);
    expect(find.text('As always, mate?'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.library_music_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Malibu Nights'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(AlbumPage), findsNothing);
    expect(find.byType(SearchStart), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(TopNavBar),
        matching: find.byIcon(Icons.more_vert_rounded),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('About Us'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomNavbar), findsNothing);
    expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(BottomNavbar), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('long press menu, swipe right favourite, search results', (
    tester,
  ) async {
    await setUpLibrary(tester);
    await tester.pumpWidget(app(const MainWrapper()));
    await settle(tester);

    await tester.tap(find.byIcon(Icons.library_music_rounded));
    await settle(tester);
    await tester.tap(find.text('Songs'));
    await settle(tester);

    final row = find.textContaining('number 1 ').first;
    await tester.longPress(row);
    await settle(tester);
    expect(find.text('Favorite'), findsOneWidget);
    expect(find.text('Add to Playlist'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
    await tester.tap(find.text('Favorite'));
    await settle(tester);
    expect(collections.isFavourite('t1'), isTrue);

    await tester.drag(row, const Offset(400, 0));
    await settle(tester);
    expect(collections.isFavourite('t1'), isFalse);
    expect(row, findsOneWidget);

    await tester.runAsync(
      () => collections.createPlaylist('Mix', songIds: ['t1', 't2']),
    );
    await settle(tester);
    await switchView(tester, 'Playlists');
    await settle(tester);
    await tester.tap(find.text('Mix'));
    await settle(tester);
    await tester.longPress(find.textContaining('number 2 '));
    await settle(tester);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(collections.playlists.single.songIds, ['t1']);

    await tester.tap(find.byIcon(Icons.search_rounded));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'number 1');
    await settle(tester);
    Finder inSearch(Finder f) =>
        find.descendant(of: find.byType(SearchView), matching: f);
    expect(inSearch(find.textContaining('number 1')), findsWidgets);
    expect(inSearch(find.textContaining('number 2 ')), findsNothing);

    await tester.tap(inSearch(find.byIcon(Icons.more_vert_rounded)).first);
    await settle(tester);
    expect(find.text('Add to Playlist'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);

    await tester.tap(inSearch(find.textContaining('number 1 ')).first);
    await settle(tester);
    expect(player.current?.id, 't1');

    await tester.enterText(find.byType(TextField).first, 'malibu');
    await settle(tester);
    expect(inSearch(find.text('Albums')), findsOneWidget);
    await tester.tap(inSearch(find.text('Malibu Nights')).first);
    await settle(tester);
    expect(find.byType(AlbumPage), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('empty search shows recents, a pick and browse chips', (
    tester,
  ) async {
    await setUpLibrary(tester);
    late SettingsController settings;
    await tester.runAsync(() async {
      settings = await SettingsController.open();
      await yoru.setEnabled(false);
    });
    SearchStart.forget();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: app(const Scaffold(body: SearchView())),
      ),
    );
    await settle(tester);

    expect(find.text('Recent searches'), findsNothing);
    expect(find.text('For you right now'), findsOneWidget);
    expect(find.byType(PickShelf), findsOneWidget);
    expect(find.text('Browse'), findsOneWidget);

    await tester.tap(find.widgetWithText(ActionChip, 'Someone Else'));
    await settle(tester);
    expect(find.text('For you right now'), findsNothing);
    await tester.tap(find.text('Someone Else').at(1));
    await settle(tester);
    expect(find.byType(ArtistPage), findsOneWidget);
    expect(settings.recentSearches, [
      'artist:${library.artists.firstWhere((a) => a.name == 'Someone Else').id}',
    ]);

    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded).last);
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'number 3');
    await settle(tester);
    await tester.tap(find.textContaining('number 3 ').first);
    await settle(tester);
    expect(player.current?.id, 't3');
    expect(settings.recentSearches.first, 'song:t3');

    await tester.enterText(find.byType(TextField), '');
    await settle(tester);
    expect(find.text('Recent searches'), findsOneWidget);
    expect(find.text('Song · LANY'), findsOneWidget);
    expect(find.text('Artist'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove').first);
    await settle(tester);
    expect(settings.recentSearches.length, 1);
    await tester.tap(find.text('Clear'));
    await settle(tester);
    expect(settings.recentSearches, isEmpty);
    expect(find.text('Recent searches'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('menu after using search does not bring the keyboard back', (
    tester,
  ) async {
    await setUpLibrary(tester);
    await tester.pumpWidget(app(const MainWrapper()));
    await settle(tester);

    await tester.tap(find.byIcon(Icons.search_rounded).last);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'lany');
    await settle(tester);
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.byIcon(Icons.library_music_rounded));
    await settle(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(LibrariesPage),
        matching: find.text('Songs'),
      ),
    );
    await settle(tester);

    await tester.longPress(find.textContaining('number 1 ').first);
    await settle(tester);
    await tester.tap(find.text('Favorite'));
    await settle(tester);
    expect(collections.isFavourite('t1'), isTrue);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(
      FocusManager.instance.primaryFocus?.context?.widget,
      isNot(isA<EditableText>()),
    );

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('album Play stops at the end; long press offers all albums', (
    tester,
  ) async {
    await setUpLibrary(tester);
    final album = library.albums.single;
    player.cycleRepeat();
    await tester.pumpWidget(app(AlbumPage(albumId: album.id)));
    await settle(tester);

    await tester.tap(find.text('Play'));
    await tester.pump();
    expect(player.current?.id, album.songs.first.id);
    expect(player.repeat, RepeatMode.off);
    expect(player.shuffle, isFalse);

    await tester.longPress(find.text('Play'));
    await settle(tester);
    expect(find.text('Just this album'), findsOneWidget);
    await tester.tap(find.text('All albums, repeat'));
    await settle(tester);
    expect(player.repeat, RepeatMode.all);

    await tester.longPress(find.text('Shuffle'));
    await settle(tester);
    await tester.tap(find.text('All albums'));
    await settle(tester);
    expect(player.shuffle, isTrue);
    expect(player.repeat, RepeatMode.off);
    expect(player.queue.length, album.songs.length);

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('playlist has Play and Shuffle without album options', (
    tester,
  ) async {
    await setUpLibrary(tester);
    late String id;
    await tester.runAsync(() async {
      id = (await collections.createPlaylist('Mine', songIds: ['t2', 't5'])).id;
    });
    await tester.pumpWidget(app(PlaylistPage(playlistId: id)));
    await settle(tester);

    await tester.tap(find.text('Shuffle'));
    await tester.pump();
    expect(player.shuffle, isTrue);
    expect(['t2', 't5'], contains(player.current?.id));

    await tester.longPress(find.text('Play'));
    await settle(tester);
    expect(find.text('All albums'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('the desktop sidebar opens every page, Our Commitment included', (
    tester,
  ) async {
    await setUpLibrary(tester);
    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpWidget(app(const MainWrapper()));
    await tester.pumpAndSettle();
    expect(find.byType(SideNavbar), findsOneWidget);
    expect(find.byType(BottomNavbar), findsNothing);
    final side = find.byType(SideNavbar);
    for (final label in [
      'Home',
      'Search',
      'Libraries',
      'Yoru',
      'Settings',
      'About Us',
      'Legal',
      'Our Commitment',
    ]) {
      expect(
        find.descendant(of: side, matching: find.text(label)),
        findsOneWidget,
        reason: label,
      );
    }
    expect(
      find.descendant(of: side, matching: find.text(SideNavbar.copyright)),
      findsOneWidget,
    );
    expect(tester.getSize(side).width, SideNavbar.width);

    await tester.tap(
      find.descendant(of: side, matching: find.text('Our Commitment')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CommitmentPage), findsOneWidget);
    expect(find.text('Everything stays on this device'), findsOneWidget);
    await tester.tap(find.text('Read the full statement'));
    await tester.pumpAndSettle();
    expect(find.text('Your data stays with you'), findsOneWidget);

    await tester.tap(
      find.descendant(of: side, matching: find.text('Libraries')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Albums'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('the phone menu has the same space above and below its rows', (
    tester,
  ) async {
    await setUpLibrary(tester);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final scale in [0.9, 1.0, 1.4]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpWidget(app(const MainWrapper()));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      Rect row(IconData icon) => tester.getRect(
        find.ancestor(of: find.byIcon(icon), matching: find.byType(InkWell)),
      );
      final bar = tester.getRect(find.byType(TopNavBar));
      final panel = tester.getRect(
        find
            .ancestor(
              of: find.byIcon(Icons.gavel_rounded),
              matching: find.byType(AnimatedPositioned),
            )
            .first,
      );
      final above = row(Icons.groups_outlined).top - bar.bottom;
      final below = panel.bottom - row(Icons.settings_outlined).bottom;
      expect(above, greaterThan(8), reason: '$scale');
      expect(below, moreOrLessEquals(above), reason: '$scale');
      await tester.pumpWidget(const SizedBox());
    }
    await tearDownLibrary(tester);
  });

  testWidgets('Our Commitment is in the phone menu too', (tester) async {
    await setUpLibrary(tester);
    await tester.pumpWidget(app(const MainWrapper()));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Our Commitment'));
    await tester.pumpAndSettle();
    expect(find.byType(CommitmentPage), findsOneWidget);
    expect(find.text('No account, no ads'), findsOneWidget);
    expect(find.byType(BottomNavbar), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets(
    'desktop: the bar opens into the panel, which resizes, maxes and is remembered',
    (tester) async {
      await setUpLibrary(tester);
      late SettingsController settings;
      await tester.runAsync(() async {
        settings = await SettingsController.open();
      });
      tester.view.physicalSize = const Size(1440, 900);
      Widget shell() => ChangeNotifierProvider.value(
        value: settings,
        child: app(const MainWrapper()),
      );
      await tester.pumpWidget(shell());
      await tester.pumpAndSettle();
      expect(find.byType(PlayerPill), findsNothing);

      await tester.runAsync(
        () => player.playQueue(library.songs, startIndex: 0),
      );
      await tester.pumpAndSettle();
      final pill = find.byType(PlayerPill);
      final panel = find.byType(MusicPlayerPage);
      expect(pill, findsOneWidget);
      expect(panel, findsNothing);
      expect(tester.getRect(pill).bottom, 900 - 16);
      expect(tester.getSize(pill).width, PlayerPill.maxWidth);
      expect(
        tester.getCenter(pill).dx,
        SideNavbar.width + (1440 - SideNavbar.width) / 2,
      );
      final play = find.descendant(
        of: pill,
        matching: find.byIcon(Icons.pause_rounded),
      );
      final bar = find.descendant(
        of: pill,
        matching: find.byType(PlayerSeekBar),
      );
      final middle = tester.getCenter(pill).dx;
      expect(tester.getCenter(play).dx, closeTo(middle, 0.5));
      expect(tester.getCenter(bar).dx, closeTo(middle, 0.5));
      expect(
        tester.getRect(bar).bottom,
        lessThanOrEqualTo(tester.getRect(play).top),
      );
      expect(find.text('Continue your music?'), findsNothing);

      await tester.tap(find.byTooltip('Open player'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 230));
      expect(panel, findsOneWidget);
      final mid = tester.getRect(
        find.ancestor(of: panel, matching: find.byType(ClipRRect)).first,
      );
      expect(mid.width, greaterThan(400));
      expect(mid.top, greaterThan(0));
      final during = tester.state(panel);
      await tester.pumpAndSettle();
      expect(identical(tester.state(panel), during), isTrue);
      expect(pill, findsNothing);
      expect(tester.getSize(panel).width, 400);
      expect(tester.widget<MusicPlayerPage>(panel).panel, isTrue);
      expect(settings.playerPanel, isTrue);

      await tester.tap(find.byIcon(Icons.lyrics_outlined));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, 480);
      final covers = find.descendant(
        of: panel,
        matching: find.byType(CoverArt),
      );
      expect(covers, findsNothing);

      await tester.drag(find.byType(PanelResizer), const Offset(-150, 0));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, 630);
      expect(settings.playerPanelWidth, 630);

      await tester.tap(find.byTooltip('Maximize'));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, 1440 - SideNavbar.width);
      expect(find.byType(SideNavbar), findsOneWidget);
      expect(covers, findsOneWidget);
      expect(settings.playerPanelMax, isTrue);
      await tester.tap(find.byTooltip('Restore'));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, 630);

      await tester.drag(find.byType(PanelResizer), const Offset(-2000, 0));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, 1440 - SideNavbar.width);
      await tester.tap(find.byTooltip('Restore'));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, 480);

      await tester.tap(find.byIcon(Icons.lyrics_outlined));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, 400);

      final queue = find.descendant(
        of: panel,
        matching: find.byType(QueueList),
      );
      await tester.tap(find.byIcon(Icons.queue_music_rounded).last);
      await tester.pumpAndSettle();
      expect(queue, findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);

      await tester.tap(find.byTooltip('Back to bar'));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(pill, findsOneWidget);
      expect(settings.playerPanel, isFalse);

      await tester.tap(
        find.descendant(of: pill, matching: find.byTooltip('Queue')),
      );
      await tester.pumpAndSettle();
      expect(queue, findsOneWidget);
      await tester.tap(find.byTooltip('Back to bar'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(of: pill, matching: find.byTooltip('Lyrics')),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, 480);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(shell());
      await tester.pumpAndSettle();
      expect(panel, findsOneWidget);
      expect(pill, findsNothing);

      await tester.tap(find.byTooltip('Back to bar'));
      await tester.pumpAndSettle();
      final side = find.byType(SideNavbar);
      await tester.tap(find.descendant(of: side, matching: find.text('Yoru')));
      await tester.pumpAndSettle();
      expect(pill, findsNothing);
      await tester.tap(find.descendant(of: side, matching: find.text('Home')));
      await tester.pumpAndSettle();
      expect(pill, findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tearDownLibrary(tester);
    },
  );

  Future<void> openPanel(WidgetTester tester) async {
    await setUpLibrary(tester);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpWidget(app(const MainWrapper()));
    await tester.pumpAndSettle();
    await tester.runAsync(() => player.playQueue(library.songs, startIndex: 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open player'));
    await tester.pumpAndSettle();
  }

  const room = 1440 - SideNavbar.width;

  testWidgets('desktop: maximize and restore slide the panel over the page', (
    tester,
  ) async {
    await openPanel(tester);
    final panel = find.byType(MusicPlayerPage);
    final cover = find.descendant(of: panel, matching: find.byType(CoverArt));
    final page = find.byType(HomePage);
    double width() => tester.getSize(panel).width;
    expect(tester.getSize(page).width, room - 400);

    Future<(List<double>, List<double>)> press(String tip) async {
      final before = width();
      await tester.tap(find.byTooltip(tip));
      await tester.pump();
      expect(width(), before);
      final widths = <double>[];
      final covers = <double>[];
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        widths.add(width());
        covers.add(tester.getSize(cover).width);
        expect(widths.last, widths.last.roundToDouble());
        expect(covers.last, lessThan(widths.last));
        if (widths.last < room) {
          expect(tester.getSize(page).width, room - 400);
        }
      }
      return (widths, covers);
    }

    final (wider, bigger) = await press('Maximize');
    expect(wider.first, inExclusiveRange(400, 560));
    expect(wider.last, room);
    expect(wider.toSet().length, greaterThan(8));
    expect(bigger[3], lessThan(bigger.last - 20));
    for (var i = 1; i < wider.length; i++) {
      expect(wider[i], greaterThanOrEqualTo(wider[i - 1]));
      expect(bigger[i], greaterThanOrEqualTo(bigger[i - 1]));
    }
    expect(page, findsNothing);

    final (narrower, smaller) = await press('Restore');
    expect(narrower.first, greaterThan(room - 160));
    expect(narrower.last, 400);
    for (var i = 1; i < narrower.length; i++) {
      expect(narrower[i], lessThanOrEqualTo(narrower[i - 1]));
      expect(smaller[i], lessThanOrEqualTo(smaller[i - 1]));
    }
    expect(page, findsOneWidget);

    await tester.tap(find.byTooltip('Maximize'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    final caught = width();
    expect(caught, inExclusiveRange(500, room - 100));
    await tester.tap(find.byTooltip('Restore'));
    await tester.pump();
    expect(width(), caught);
    await tester.pump(const Duration(milliseconds: 16));
    expect(width(), closeTo(caught, 40));
    await tester.pumpAndSettle();
    expect(width(), 400);

    await tester.tap(find.byTooltip('Maximize'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    final grip = await tester.startGesture(
      tester.getCenter(find.byType(PanelResizer)),
      kind: PointerDeviceKind.mouse,
    );
    await grip.moveBy(const Offset(-10, 0));
    await tester.pump();
    final held = width();
    expect(held, closeTo(caught, 40));
    await tester.pump(const Duration(milliseconds: 200));
    expect(width(), held);
    await grip.moveBy(const Offset(-50, 0));
    await tester.pump();
    expect(width(), held + 50);
    await grip.up();

    await tester.tap(find.byTooltip('Maximize'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back to bar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(panel, findsOneWidget);
    expect(tester.getSize(page).width, room);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('desktop: the pages behind rest while the panel stretches', (
    tester,
  ) async {
    await openPanel(tester);
    await tester.tap(find.byTooltip('Maximize'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final pages = tester.element(
      find.ancestor(
        of: find.byType(HomePage),
        matching: find.byType(IndexedStack),
      ),
    );
    var rebuilt = 0;
    var behind = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      rebuilt++;
      element.visitAncestorElements((a) {
        if (a == pages) behind++;
        return a != pages;
      });
    };
    try {
      await tester.pump(const Duration(milliseconds: 40));
    } finally {
      debugOnRebuildDirtyWidget = null;
    }
    expect(rebuilt, greaterThan(0));
    expect(behind, 0);
    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('desktop: turning lyrics off plays the same move backwards', (
    tester,
  ) async {
    await openPanel(tester);
    await tester.tap(find.byTooltip('Maximize'));
    await tester.pumpAndSettle();
    final stage = find.byType(PanelStage);
    final cover = find.descendant(of: stage, matching: find.byType(CoverArt));
    final words = find.descendant(
      of: stage,
      matching: find.byType(PlayerLyrics),
    );
    final button = find.byIcon(Icons.lyrics_outlined);
    double fade(Finder f) => tester
        .widget<Opacity>(
          find.ancestor(of: f, matching: find.byType(Opacity)).first,
        )
        .opacity;

    Future<List<double>> press() async {
      await tester.tap(button);
      await tester.pump();
      final centers = [tester.getCenter(cover).dx];
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        final art = tester.getRect(cover);
        centers.add(art.center.dx);
        expect(fade(cover), 1);
        if (words.evaluate().isNotEmpty && fade(words) > 0) {
          expect(tester.getRect(words).left, greaterThan(art.right));
        }
      }
      return centers;
    }

    final middle = tester.getCenter(cover).dx;
    final aside = await press();
    expect(aside.first, middle);
    expect(aside.last, lessThan(middle - 200));
    expect(fade(words), 1);
    for (var i = 1; i < aside.length; i++) {
      expect(aside[i], lessThanOrEqualTo(aside[i - 1]));
    }

    final back = await press();
    expect(back.first, aside.last);
    expect(back[1] - aside.last, lessThan((middle - aside.last) * 0.3));
    expect(back.last, middle);
    expect(words, findsNothing);
    for (var i = 1; i < back.length; i++) {
      expect(back[i], greaterThanOrEqualTo(back[i - 1]));
    }

    for (var i = 0; i < 6; i++) {
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(tester.getCenter(cover).dx, middle);
    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('desktop: the wide player takes hurried presses at any size', (
    tester,
  ) async {
    await openPanel(tester);
    final random = math.Random(7);
    const icons = [
      Icons.lyrics_outlined,
      Icons.queue_music_rounded,
      Icons.open_in_full_rounded,
      Icons.close_fullscreen_rounded,
    ];
    for (final size in const [
      Size(1440, 900),
      Size(1366, 640),
      Size(1140, 560),
      Size(1920, 1080),
    ]) {
      tester.view.physicalSize = size;
      await tester.pump();
      for (var i = 0; i < 30; i++) {
        final button = find.descendant(
          of: find.byType(MusicPlayerPage),
          matching: find.byIcon(icons[random.nextInt(icons.length)]),
        );
        if (button.evaluate().isNotEmpty) {
          await tester.tap(button.last, warnIfMissed: false);
        }
        await tester.pump(Duration(milliseconds: 20 + random.nextInt(160)));
        expect(tester.takeException(), isNull, reason: '$size $i');
      }
      await tester.pumpAndSettle();
      final full = find.byTooltip('Maximize');
      if (full.evaluate().isNotEmpty) await tester.tap(full);
      await tester.pumpAndSettle();
      final page = tester.getRect(find.byType(MusicPlayerPage));
      final pause = tester.getRect(
        find.descendant(
          of: find.byType(MusicPlayerPage),
          matching: find.byIcon(Icons.pause_rounded),
        ),
      );
      final queue = tester.getRect(find.byIcon(Icons.queue_music_rounded).last);
      expect(pause.bottom, lessThan(page.bottom), reason: '$size');
      expect(queue.right, greaterThan(page.right - 140), reason: '$size');
      expect(tester.takeException(), isNull, reason: '$size');
    }
    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('desktop: with animations removed the panel changes at once', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await openPanel(tester);
    final panel = find.byType(MusicPlayerPage);
    await tester.tap(find.byTooltip('Maximize'));
    await tester.pump();
    expect(tester.getSize(panel).width, room);
    await tester.tap(find.byIcon(Icons.lyrics_outlined));
    await tester.pump();
    final cover = find.descendant(of: panel, matching: find.byType(CoverArt));
    expect(tester.getCenter(cover).dx, lessThan(SideNavbar.width + room / 2));
    await tester.tap(find.byTooltip('Restore'));
    await tester.pump();
    expect(tester.getSize(panel).width, 480);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('desktop pages open between the sidebar and the player', (
    tester,
  ) async {
    await setUpLibrary(tester);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpWidget(app(const MainWrapper()));
    await tester.pumpAndSettle();
    await tester.runAsync(() => player.playQueue(library.songs, startIndex: 0));
    await tester.pumpAndSettle();

    final side = find.byType(SideNavbar);
    await tester.tap(
      find.descendant(of: side, matching: find.text('Libraries')),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: side, matching: find.text('Songs')),
      findsOneWidget,
    );
    await tester.tap(find.descendant(of: side, matching: find.text('Albums')));
    await tester.pumpAndSettle();
    expect(find.text('Sort by: Name'), findsNothing);
    expect(find.byIcon(Icons.expand_more_rounded), findsNothing);
    await tester.tap(find.text('Malibu Nights').first);
    await tester.pumpAndSettle();
    expect(find.byType(AlbumPage), findsOneWidget);
    expect(side, findsOneWidget);
    expect(find.byType(PlayerPill), findsOneWidget);
    final album = tester.getRect(find.byType(AlbumPage));
    expect(album.left, SideNavbar.width);
    expect(album.right, 1440);

    SideNavbar bar() => tester.widget<SideNavbar>(side);
    expect(bar().yoruSelected, isFalse);
    expect(bar().currentIndex, ShellController.libraries);
    expect(bar().libraryView, LibraryView.albums);
    await tester.tap(find.descendant(of: side, matching: find.text('Yoru')));
    await tester.pumpAndSettle();
    expect(side, findsOneWidget);
    expect(bar().yoruSelected, isTrue);
    expect(bar().currentIndex, -1);
    final pill = find.ancestor(
      of: find.descendant(of: side, matching: find.text('Yoru')),
      matching: find.byType(Material),
    );
    expect(
      tester.widget<Material>(pill.first).color,
      isNot(Colors.transparent),
    );

    await tester.tap(find.descendant(of: side, matching: find.text('Home')));
    await tester.pumpAndSettle();
    expect(find.byType(AlbumPage), findsNothing);
    expect(find.text('As always, mate?'), findsOneWidget);
    expect(bar().yoruSelected, isFalse);
    expect(bar().currentIndex, ShellController.home);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('a wide Player window has favourite, more, shuffle and repeat', (
    tester,
  ) async {
    await setUpLibrary(tester);
    await tester.runAsync(() => player.playQueue(library.songs, startIndex: 0));
    for (final size in const [
      Size(1920, 1048),
      Size(1366, 768),
      Size(1280, 800),
      Size(760, 520),
      Size(700, 300),
      Size(570, 400),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(app(const PlayerWindow(view: 0)));
      await settle(tester);
      expect(tester.takeException(), isNull, reason: '$size');
      final extras = WideLayout.coverFor(size) >= WideLayout.extrasFrom;
      for (final icon in [
        Icons.star_outline_rounded,
        Icons.more_vert_rounded,
        Icons.shuffle_rounded,
        Icons.repeat_rounded,
      ]) {
        expect(
          find.byIcon(icon),
          extras ? findsOneWidget : findsNothing,
          reason: '$size $icon',
        );
      }
    }
    tester.view.physicalSize = const Size(1366, 768);
    await tester.pumpWidget(app(const PlayerWindow(view: 0)));
    await settle(tester);
    await tester.runAsync(() async {
      await tester.tap(find.byIcon(Icons.shuffle_rounded));
      await tester.tap(find.byIcon(Icons.repeat_rounded));
      await tester.tap(find.byIcon(Icons.star_outline_rounded));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await settle(tester);
    expect(player.shuffle, isTrue);
    expect(player.repeat, isNot(RepeatMode.off));
    expect(collections.isFavourite(player.current!.id), isTrue);
    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Add to queue'), findsOneWidget);
    await tester.tapAt(const Offset(5, 760));
    await tester.pumpAndSettle();
    await waitNoticeGone(tester);
    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('the pill stays balanced at every width, docked or detached', (
    tester,
  ) async {
    await setUpLibrary(tester);
    await tester.runAsync(() => player.playQueue(library.songs, startIndex: 0));
    for (final width in const [500.0, 620.0, 760.0, 860.0, 900.0]) {
      for (final dock in [null, () {}]) {
        tester.view.physicalSize = Size(width, 400);
        await tester.pumpWidget(
          app(
            Scaffold(
              body: Center(
                child: PlayerPill(onOpen: (_) {}, onDock: dock),
              ),
            ),
          ),
        );
        await settle(tester);
        expect(tester.takeException(), isNull, reason: '$width');
        expect(
          tester.getCenter(find.byIcon(Icons.pause_rounded)).dx,
          closeTo(width / 2, 0.5),
        );
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('the detached pill stretches up to show the queue', (
    tester,
  ) async {
    await setUpLibrary(tester);
    tester.view.physicalSize = const Size(1000, 700);
    await tester.runAsync(() => player.playQueue(library.songs, startIndex: 6));
    Widget stage(double room, VoidCallback? dock) => app(
      Scaffold(
        body: Stack(
          children: [
            Positioned(
              left: 50,
              width: 900,
              bottom: 16,
              child: PlayerPill(onOpen: (_) {}, onDock: dock, room: room),
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(stage(668, () {}));
    await settle(tester);
    final pill = find.byType(PlayerPill);
    final list = find.byType(QueueList);
    final button = find.byTooltip('Queue');
    final playing = find.descendant(
      of: list,
      matching: find.byIcon(Icons.graphic_eq_rounded),
    );
    expect(tester.getSize(pill).height, PlayerPill.height);
    final spot = tester.getCenter(button);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(list, findsOneWidget);
    expect(
      tester.getSize(pill).height,
      PlayerPill.height + PlayerPill.queueHeight,
    );
    expect(tester.getRect(pill).bottom, 700 - 16);
    expect(tester.getCenter(button), spot);
    expect(playing.hitTestable(), findsOneWidget);
    await tester.drag(list, const Offset(0, 150));
    await tester.pumpAndSettle();
    expect(list, findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(list, findsNothing);
    expect(tester.getSize(pill).height, PlayerPill.height);

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(list, findsNothing);

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(500, 40));
    await tester.pumpAndSettle();
    expect(list, findsNothing);

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.pumpWidget(stage(668, null));
    await tester.pumpAndSettle();
    expect(list, findsNothing);

    await tester.pumpWidget(stage(200, () {}));
    await settle(tester);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
  });

  testWidgets('the desktop song list fades right under its header', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await setUpLibrary(tester);
    tester.view.physicalSize = const Size(1000, 560);
    final view = ValueNotifier<LibraryView?>(LibraryView.songs);
    await tester.pumpWidget(app(Scaffold(body: LibrariesPage(view: view))));
    await settle(tester);
    final edges = find.byWidgetPredicate(
      (w) => w is FadedEdges && w.axis == Axis.vertical,
    );
    final first = tester.getRect(find.byType(MediaRow).first);
    final under = tester.widget<FadedEdges>(edges).under;
    expect(under, greaterThan(40));
    expect(first.top, closeTo(under + 4, 0.5));
    tester
        .state<ScrollableState>(
          find.descendant(of: edges, matching: find.byType(Scrollable)),
        )
        .position
        .jumpTo(90);
    await settle(tester);
    expect(tester.widget<FadedEdges>(edges).start, 40);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the desktop queue fades only where songs are hidden', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await setUpLibrary(tester);
    tester.view.physicalSize = const Size(1000, 700);
    await tester.runAsync(() => player.playQueue(library.songs));
    await tester.pumpWidget(
      app(
        Scaffold(
          body: Stack(
            children: [
              Positioned(
                left: 50,
                width: 900,
                bottom: 16,
                child: PlayerPill(onOpen: (_) {}, onDock: () {}, room: 668),
              ),
            ],
          ),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.byTooltip('Queue'));
    await tester.pumpAndSettle();
    final list = find.byType(QueueList);
    (double, double) fade() {
      final edges = tester.widget<FadedEdges>(
        find.descendant(of: list, matching: find.byType(FadedEdges)),
      );
      return (edges.start, edges.end);
    }

    final scroll = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)),
        )
        .position;
    expect(fade(), (0.0, 40.0));
    scroll.jumpTo(200);
    await tester.pumpAndSettle();
    expect(fade(), (40.0, 40.0));
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(fade(), (40.0, 0.0));
    await tester.runAsync(
      () => player.playQueue(library.songs.take(2).toList()),
    );
    await tester.pumpAndSettle();
    expect(fade(), (0.0, 0.0));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tearDownLibrary(tester);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'on desktop the queue and song rows use right click, not swipes',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await setUpLibrary(tester);
      tester.view.physicalSize = const Size(1000, 700);
      await tester.runAsync(
        () => player.playQueue(library.songs.take(5).toList(), startIndex: 0),
      );
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Stack(
              children: [
                Positioned(
                  left: 50,
                  width: 900,
                  bottom: 16,
                  child: PlayerPill(onOpen: (_) {}, onDock: () {}, room: 668),
                ),
              ],
            ),
          ),
        ),
      );
      await settle(tester);
      await tester.tap(find.byTooltip('Queue'));
      await tester.pumpAndSettle();
      final list = find.byType(QueueList);
      List<String> ids() => player.queue.map((s) => s.id).toList();
      Finder row(int i) =>
          find.descendant(of: list, matching: find.text(player.queue[i].title));
      Future<void> pick(Finder target, String label) async {
        await tester.tap(
          target,
          buttons: kSecondaryButton,
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      expect(find.textContaining('right-click a song'), findsOneWidget);
      expect(find.byType(Dismissible), findsNothing);
      var before = ids();
      await tester.drag(
        row(1),
        const Offset(-600, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(ids(), before);

      await pick(row(1), 'Remove');
      expect(ids(), [before[0], ...before.skip(2)]);
      expect(list, findsOneWidget);

      before = ids();
      await pick(row(3), 'Play next');
      expect(ids(), [before[0], before[3], before[1], before[2]]);
      expect(list, findsOneWidget);

      before = ids();
      final handle = find.descendant(
        of: find.ancestor(of: row(3), matching: find.byType(ListTile)),
        matching: find.byIcon(Icons.drag_handle_rounded),
      );
      final hand = await tester.startGesture(
        tester.getCenter(handle),
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 10; i++) {
        await hand.moveBy(const Offset(0, -13));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await hand.up();
      await tester.pumpAndSettle();
      expect(ids(), [before[0], before[3], before[1], before[2]]);
      expect(list, findsOneWidget);

      final song = library.songs.first;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: SongSwipe(
              song: song,
              onDelete: () => fail('swiped away'),
              child: SizedBox(height: 60, child: Text(song.title)),
            ),
          ),
        ),
      );
      await tester.drag(
        find.text(song.title),
        const Offset(600, 0),
        kind: PointerDeviceKind.mouse,
        warnIfMissed: false,
      );
      await settle(tester);
      expect(collections.isFavourite(song.id), isFalse);
      expect(find.byType(Dismissible), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tearDownLibrary(tester);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
