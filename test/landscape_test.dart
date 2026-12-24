import 'dart:io';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/app/layout.dart';
import 'package:foryou_music/l10n/gen/app_localizations.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/pages/album.dart';
import 'package:foryou_music/pages/artist.dart';
import 'package:foryou_music/pages/main_wrapper.dart';
import 'package:foryou_music/pages/music_player.dart';
import 'package:foryou_music/pages/settings/settings.dart';
import 'package:foryou_music/pages/yoru.dart';
import 'package:foryou_music/providers/collections_controller.dart';
import 'package:foryou_music/providers/library_controller.dart';
import 'package:foryou_music/providers/notice_controller.dart';
import 'package:foryou_music/providers/player_controller.dart';
import 'package:foryou_music/providers/shell_controller.dart';
import 'package:foryou_music/providers/yoru_controller.dart';
import 'package:foryou_music/services/library_repository.dart';
import 'package:foryou_music/services/lyrics/lyrics_service.dart';
import 'package:foryou_music/widgets/add_to_playlist_sheet.dart';
import 'package:foryou_music/widgets/bottom_navbar.dart';
import 'package:foryou_music/widgets/collection_view.dart';
import 'package:foryou_music/widgets/cover_art.dart';
import 'package:foryou_music/widgets/mini_shell.dart';
import 'package:foryou_music/widgets/note_sheet.dart';
import 'package:foryou_music/widgets/notice/notice_layer.dart';
import 'package:foryou_music/widgets/search_view.dart';
import 'package:foryou_music/widgets/shell_pages.dart';
import 'package:foryou_music/widgets/side_navbar.dart';
import 'package:foryou_music/widgets/top_navbar.dart';
import 'package:hive_ce/hive.dart';
import 'package:provider/provider.dart';

import 'fakes/fake_engine.dart';
import 'fakes/temp_dir.dart';

const upright = Size(360, 803);
const sideways = Size(803, 360);

const lrc = '''
[00:05.00]Paper boats along the gutter
[00:10.00]Drifting slowly to the sea
[00:15.00]Every light is getting smaller
''';

Song track(int n) => Song(
  id: 't$n',
  title: 'Song number $n',
  artist: n.isEven ? 'Someone' : 'Somebody Else',
  album: 'Album ${(n + 1) ~/ 2}',
  albumArtist: 'Someone',
  genre: 'Pop',
  year: 2020,
  trackNumber: n,
  durationMs: 200000,
  uri: 'file:///m/$n.mp3',
  sourceId: 's',
  playCount: 20 - n,
  lastPlayedMs: 1000 + n,
);

void main() {
  late Directory dir;
  late LibraryController library;
  late CollectionsController collections;
  late YoruController yoru;
  late PlayerController player;
  final songs = [for (var i = 1; i <= 12; i++) track(i)];

  void turn(
    WidgetTester tester,
    Size size, {
    EdgeInsets? inset,
    double keyboard = 0,
  }) {
    final pad =
        inset ??
        (size.width > size.height
            ? const EdgeInsets.only(top: 24, bottom: 16)
            : const EdgeInsets.only(top: 22, bottom: 16));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.viewPadding = FakeViewPadding(
      left: pad.left,
      top: pad.top,
      right: pad.right,
      bottom: pad.bottom,
    );
    tester.view.padding = FakeViewPadding(
      left: pad.left,
      top: pad.top,
      right: pad.right,
      bottom: keyboard > 0 ? 0 : pad.bottom,
    );
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  }

  Future<void> settle(WidgetTester tester, [int rounds = 5]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> open(
    WidgetTester tester, {
    Widget home = const MainWrapper(),
    Locale locale = const Locale('en'),
    bool play = true,
  }) async {
    await tester.runAsync(() async {
      final inter = FontLoader('Inter');
      for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
        if (!f.path.contains('Inter_')) continue;
        inter.addFont(f.readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await inter.load();
      dir = tempDir('foryou_sideways');
      Hive.init(dir.path);
      final repo = await LibraryRepository.open();
      await repo.putSongs(songs);
      library = LibraryController(repo);
      collections = await CollectionsController.open();
      yoru = await YoruController.create();
      await yoru.markIntroSeen();
    });
    player = PlayerController(FakeEngine(), recordPlay: (_) async {});
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider.value(value: LyricsService(embedded: (_) async => lrc)),
          ChangeNotifierProvider.value(value: yoru),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: collections),
          ChangeNotifierProvider(create: (_) => ShellController()),
          ChangeNotifierProvider(create: (_) => NoticeController()),
          ChangeNotifierProvider.value(value: player),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
          builder: (context, child) => NoticeLayer(child: child!),
        ),
      ),
    );
    await settle(tester);
    if (!play) return;
    await player.playQueue(songs);
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    var closed = false;
    Hive.close().then((_) => closed = true);
    for (var i = 0; !closed; i++) {
      if (i > 500) fail('Hive did not close');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.runAsync(() async => dir.deleteSync(recursive: true));
  }

  Finder rail(String label) =>
      find.descendant(of: find.byType(MiniRail), matching: find.text(label));

  Future<void> goTo(WidgetTester tester, String label) async {
    await tester.tap(rail(label).hitTestable());
    await settle(tester);
  }

  String chosen(WidgetTester tester) {
    final bold = [
      for (final label in ['Home', 'Search', 'Libraries', 'Yoru', 'More'])
        if (tester.widget<Text>(rail(label).last).style!.fontWeight ==
            FontWeight.w600)
          label,
    ];
    return bold.join('+');
  }

  Finder tip(String message) => find.byTooltip(message).hitTestable();

  test('the screen size picks the phone, the mini or the desktop layout', () {
    for (final (size, layout) in [
      (upright, AppLayout.phone),
      (sideways, AppLayout.mini),
      (const Size(640, 360), AppLayout.mini),
      (const Size(932, 430), AppLayout.mini),
      (const Size(560, 300), AppLayout.mini),
      (const Size(500, 320), AppLayout.phone),
      (const Size(600, 960), AppLayout.phone),
      (const Size(839, 600), AppLayout.phone),
      (const Size(960, 600), AppLayout.desktop),
      (const Size(840, 480), AppLayout.desktop),
      (const Size(1920, 1080), AppLayout.desktop),
    ]) {
      expect(AppLayout.of(size), layout, reason: '$size');
    }
  });

  testWidgets('a sideways phone gets the side rail and one slim pill', (
    tester,
  ) async {
    turn(tester, sideways);
    await open(tester);
    expect(find.byType(MiniRail), findsOneWidget);
    expect(find.byType(BottomNavbar), findsNothing);
    expect(find.byType(TopNavBar), findsNothing);
    expect(find.byType(SideNavbar), findsNothing);
    expect(chosen(tester), 'Home');

    final bar = tester.getRect(find.byType(MiniRail));
    expect(bar, const Rect.fromLTWH(0, 0, MiniRail.width, 360));
    final pill = tester.getRect(find.byType(PlayerPill));
    expect(pill.height, PlayerPill.miniHeight);
    expect(pill.left - bar.right, MiniPill.side);
    expect(803 - pill.right, MiniPill.side);
    expect(pill.bottom, lessThanOrEqualTo(360 - 16));
    expect(pill.top, greaterThan(360 * 0.75));
    final shade = find.descendant(
      of: find.byType(PlayerPill),
      matching: find.byType(Material),
    );
    expect(tester.widget<Material>(shade.first).color!.a, closeTo(0.5, 0.01));

    final widths = {
      for (final e in find.byType(InkWell).evaluate())
        if (e.findAncestorWidgetOfExactType<MiniRail>() != null)
          (e.renderObject! as RenderBox).size.width,
    };
    expect(widths, hasLength(1));

    await goTo(tester, 'Libraries');
    expect(chosen(tester), 'Libraries');
    expect(find.text('New playlist').hitTestable(), findsOneWidget);
    await goTo(tester, 'Search');
    expect(chosen(tester), 'Search');
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    await goTo(tester, 'Yoru');
    expect(chosen(tester), 'Yoru');
    expect(find.byType(YoruPage), findsOneWidget);
    await goTo(tester, 'Yoru');
    expect(find.byType(YoruPage), findsOneWidget);

    await goTo(tester, 'More');
    for (final page in ['Legal', 'Our Commitment', 'About Us', 'Settings']) {
      expect(find.text(page).hitTestable(), findsOneWidget, reason: page);
    }
    await tester.tap(find.text('Settings'));
    await settle(tester);
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.byType(YoruPage), findsNothing);
    expect(chosen(tester), 'More');

    await goTo(tester, 'Home');
    expect(find.byType(SettingsPage), findsNothing);
    expect(chosen(tester), 'Home');
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('turning the phone keeps the open page and the search', (
    tester,
  ) async {
    turn(tester, upright);
    await open(tester);
    await tester.tap(find.text('Libraries'));
    await settle(tester);
    await tester.tap(find.text('Albums').first);
    await settle(tester);
    await tester.tap(find.text('Album 1').first);
    await settle(tester);
    expect(find.byType(AlbumPage), findsOneWidget);

    turn(tester, sideways);
    await settle(tester);
    expect(find.byType(AlbumPage), findsOneWidget);
    expect(chosen(tester), 'Libraries');
    expect(find.byType(MiniPill).hitTestable(), findsOneWidget);
    turn(tester, upright);
    await settle(tester);
    expect(find.byType(AlbumPage), findsOneWidget);
    expect(find.byType(BottomNavbar).hitTestable(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Albums').hitTestable(), findsWidgets);

    await tester.tap(find.byIcon(Icons.search_rounded).hitTestable().last);
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'number 7');
    await settle(tester);
    for (final size in [sideways, upright]) {
      turn(tester, size);
      await settle(tester);
      expect(find.byType(SearchView), findsOneWidget);
      expect(find.text('number 7'), findsOneWidget);
      expect(find.text('Song number 7').hitTestable(), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('a closed menu never peeks out, whatever the height', (
    tester,
  ) async {
    turn(tester, upright);
    await open(tester);
    for (final size in [
      upright,
      const Size(360, 640),
      const Size(500, 330),
      const Size(420, 480),
      const Size(800, 600),
    ]) {
      turn(tester, size);
      await settle(tester, 3);
      expect(find.byType(TopNavBar), findsOneWidget);
      for (final page in ShellPage.menu) {
        final icon = find.byIcon(page.icon);
        final list = find.ancestor(
          of: icon,
          matching: find.byType(SingleChildScrollView),
        );
        expect(
          tester.getRect(icon).intersect(tester.getRect(list)).bottom,
          lessThanOrEqualTo(0),
          reason: '${page.name} at $size',
        );
      }
      await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
      await settle(tester, 4);
      final last = find.byIcon(ShellPage.menu.last.icon);
      await tester.ensureVisible(last);
      await settle(tester, 2);
      expect(last.hitTestable(), findsOneWidget, reason: '$size');
      await tester.binding.handlePopRoute();
      await settle(tester, 4);
    }

    await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
    await settle(tester);
    turn(tester, sideways);
    await settle(tester);
    turn(tester, upright);
    await settle(tester);
    expect(
      tester.getRect(find.byIcon(ShellPage.menu.last.icon)).bottom,
      lessThanOrEqualTo(0),
    );
    await close(tester);
  });

  testWidgets('the slim pill opens the Player on the view that was asked', (
    tester,
  ) async {
    turn(tester, sideways);
    await open(tester);
    Future<void> press(IconData icon) async {
      await tester.tap(
        find.descendant(
          of: find.byType(PlayerPill),
          matching: find.byIcon(icon),
        ),
      );
      await settle(tester);
      expect(find.byType(MusicPlayerPage), findsOneWidget);
    }

    Future<void> leave() async {
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(MusicPlayerPage), findsNothing);
    }

    final line = find.textContaining('Paper boats');
    await press(Icons.keyboard_arrow_up_rounded);
    expect(line.hitTestable(), findsNothing);
    expect(find.byType(QueueList), findsNothing);
    await leave();
    await press(Icons.lyrics_outlined);
    expect(line.hitTestable(), findsOneWidget);
    await leave();
    await press(Icons.queue_music_rounded);
    expect(find.byType(QueueList), findsOneWidget);
    await leave();
    await close(tester);
  });

  testWidgets('sideways Player: cover, lyrics or queue left, controls right', (
    tester,
  ) async {
    for (final size in [sideways, const Size(640, 360), const Size(932, 430)]) {
      turn(tester, size);
      await open(tester);
      await tester.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
      await settle(tester);
      final middle = size.width / 2;
      final page = find.byType(MusicPlayerPage);
      Finder inPage(Finder f) => find.descendant(of: page, matching: f);
      Rect biggest() => inPage(find.byType(CoverArt))
          .evaluate()
          .map((e) => tester.getRect(find.byWidget(e.widget)))
          .reduce((a, b) => a.width >= b.width ? a : b);

      final cover = biggest();
      expect(cover.width, greaterThan(size.height * 0.6), reason: '$size');
      expect(cover.width, closeTo(cover.height, 0.5));
      expect(cover.right, lessThan(middle));
      expect(cover.top, greaterThanOrEqualTo(24));
      expect(cover.bottom, lessThanOrEqualTo(size.height - 16));
      for (final button in ['Favorite', 'More', 'Pause', 'Next', 'Lyrics']) {
        final r = tester.getRect(
          inPage(find.byTooltip(button)).hitTestable().first,
        );
        expect(r.left, greaterThan(middle - 16), reason: '$button at $size');
        expect(r.bottom, lessThanOrEqualTo(size.height - 16));
      }

      await tester.tap(inPage(find.byIcon(Icons.lyrics_outlined)));
      await settle(tester);
      final line = tester.getRect(find.textContaining('Paper boats').first);
      expect(line.right, lessThan(middle), reason: '$size');

      await tester.tap(inPage(find.byIcon(Icons.queue_music_rounded)));
      await settle(tester);
      final queue = tester.getRect(find.byType(QueueList));
      expect(queue.right, lessThan(middle), reason: '$size');
      expect(find.text('Song number 2').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Song number 3').hitTestable());
      await settle(tester);
      expect(player.current!.id, 't3');
      expect(find.byType(QueueList), findsNothing);

      await tester.tap(inPage(find.byIcon(Icons.queue_music_rounded)));
      await settle(tester);
      turn(tester, upright);
      await settle(tester);
      expect(find.byType(QueueList), findsNothing);
      expect(find.byType(MusicPlayerPage), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$size');
      await close(tester);
    }
  });

  testWidgets('nothing spills over sideways, small screens and large text', (
    tester,
  ) async {
    turn(tester, sideways);
    await open(tester);
    for (final (size, scale) in [
      (const Size(568, 320), 1.0),
      (const Size(640, 360), 1.3),
      (sideways, 0.9),
      (sideways, 2.0),
      (const Size(932, 430), 1.3),
    ]) {
      turn(tester, size);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await settle(tester, 2);
      final where = '$size x$scale';
      expect(tester.takeException(), isNull, reason: 'home $where');
      for (final label in ['Libraries', 'Search', 'Yoru']) {
        await tester.ensureVisible(rail(label).last);
        await goTo(tester, label);
        expect(tester.takeException(), isNull, reason: '$label $where');
      }
      final context = tester.element(find.byType(MiniRail).last);
      final nav = Navigator.of(context)..popUntil((r) => r.isFirst);
      for (final (name, page) in [
        ('album', AlbumPage(albumId: library.albums.first.id)),
        ('artist', ArtistPage(artistId: library.artists.first.id)),
        ('settings', const SettingsPage()),
        ('player', const MusicPlayerPage()),
      ]) {
        nav.push(MaterialPageRoute<void>(builder: (_) => page));
        await settle(tester, 4);
        expect(tester.takeException(), isNull, reason: '$name $where');
        nav.pop();
        await settle(tester, 3);
      }
      await tester.ensureVisible(rail('Home').last);
      await goTo(tester, 'Home');
    }
    await close(tester);
  });

  testWidgets('nothing hides under a notch or a side navigation bar', (
    tester,
  ) async {
    const inset = EdgeInsets.only(left: 32, top: 24, right: 48);
    turn(tester, sideways, inset: inset);
    await open(tester);
    expect(tester.getRect(find.byType(MiniRail)).width, 32 + MiniRail.width);
    expect(tester.getRect(rail('Home')).left, greaterThan(32));
    expect(
      tester.getRect(find.byType(PlayerPill)).right,
      803 - 48 - MiniPill.side,
    );
    final nav = Navigator.of(tester.element(find.byType(MiniRail)));
    for (final page in [
      AlbumPage(albumId: library.albums.first.id),
      ArtistPage(artistId: library.artists.first.id),
      const SettingsPage(),
    ]) {
      nav.push(MaterialPageRoute<void>(builder: (_) => page));
      await settle(tester, 4);
      final shown = find.byType(page.runtimeType);
      for (final e
          in find
              .descendant(of: shown, matching: find.byType(InkResponse))
              .evaluate()) {
        final box = e.renderObject! as RenderBox;
        final right = box.localToGlobal(box.size.bottomRight(Offset.zero)).dx;
        expect(right, lessThanOrEqualTo(803 - 48), reason: '$page');
      }
      nav.pop();
      await settle(tester, 3);
    }
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
    await settle(tester);
    expect(tester.getRect(tip('More')).right, lessThanOrEqualTo(803 - 48));
    await close(tester);
  });

  testWidgets('typing sideways stays above the keyboard', (tester) async {
    const keyboard = 205.0;
    const seen = 360 - keyboard;
    turn(tester, sideways);
    await open(tester);
    await goTo(tester, 'Search');
    turn(tester, sideways, keyboard: keyboard);
    await tester.enterText(find.byType(TextField), 'number 7');
    await settle(tester);
    expect(tester.getRect(find.byType(TextField)).bottom, lessThan(seen));
    expect(tester.getRect(find.text('Song number 7')).bottom, lessThan(seen));
    expect(tester.takeException(), isNull);
    turn(tester, sideways);
    await goTo(tester, 'Home');

    final context = tester.element(find.byType(MainWrapper));
    String? name;
    askPlaylistName(context).then((v) => name = v);
    await settle(tester);
    turn(tester, sideways, keyboard: keyboard);
    await settle(tester);
    final field = find.byType(TextField).hitTestable();
    await tester.enterText(field, 'Rainy days');
    for (final f in [field, find.text('Cancel'), find.text('Create')]) {
      final r = tester.getRect(f.hitTestable());
      expect(r.top, greaterThanOrEqualTo(24));
      expect(r.bottom, lessThan(seen));
    }
    await tester.tap(find.text('Create'));
    await settle(tester);
    expect(name, 'Rainy days');

    if (!context.mounted) fail('the page went away');
    await tester.runAsync(() => collections.setNote('t1', 'An old note'));
    final done = editNote(context, songs.first);
    await settle(tester);
    turn(tester, sideways, keyboard: keyboard);
    await settle(tester);
    final note = find.descendant(
      of: find.byType(NoteSheet),
      matching: find.byType(TextField),
    );
    for (final f in [note, find.text('Save note'), find.text('Remove note')]) {
      final r = tester.getRect(f.hitTestable());
      expect(r.top, greaterThanOrEqualTo(24));
      expect(r.bottom, lessThan(seen));
    }
    await tester.enterText(note, 'Rain at the bus stop\n' * 8);
    await settle(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Save note'));
    await settle(tester);
    await tester.runAsync(() => done);
    expect(collections.noteOf('t1'), startsWith('Rain at the bus stop'));
    await close(tester);
  });

  testWidgets('a short desktop window scrolls its sidebar', (tester) async {
    turn(tester, const Size(1024, 500), inset: EdgeInsets.zero);
    await open(tester);
    await tester.tap(find.text('Libraries'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    final last = find.text(SideNavbar.copyright);
    expect(tester.getRect(last).bottom, greaterThan(500));
    await tester.ensureVisible(last);
    await settle(tester);
    expect(tester.getRect(last).bottom, lessThanOrEqualTo(500));
    turn(tester, const Size(1024, 800), inset: EdgeInsets.zero);
    await settle(tester);
    expect(tester.getRect(last).bottom, 800 - 20);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('album buttons fit in every width and language', (tester) async {
    for (final locale in AppLocalizations.supportedLocales) {
      turn(tester, const Size(1200, 800), inset: EdgeInsets.zero);
      await open(
        tester,
        locale: locale,
        play: false,
        home: Scaffold(
          body: CollectionView(title: 'An album', subtitle: '', songs: songs),
        ),
      );
      for (final width in [841.0, 700.0, 660.0, 640.0, 560.0, 480.0, 320.0]) {
        turn(tester, Size(width, 800), inset: EdgeInsets.zero);
        await settle(tester, 1);
        expect(tester.takeException(), isNull, reason: '$locale at $width');
      }
      turn(tester, const Size(568, 320));
      await settle(tester, 1);
      expect(tester.takeException(), isNull, reason: '$locale sideways');
      await close(tester);
    }
  });
}
