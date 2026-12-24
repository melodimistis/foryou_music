import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/app/theme.dart';
import 'package:foryou_music/l10n/l10n.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/pages/main_wrapper.dart';
import 'package:foryou_music/pages/music_player.dart';
import 'package:foryou_music/pages/room.dart';
import 'package:foryou_music/providers/collections_controller.dart';
import 'package:foryou_music/providers/library_controller.dart';
import 'package:foryou_music/providers/notice_controller.dart';
import 'package:foryou_music/providers/player_controller.dart';
import 'package:foryou_music/providers/room_controller.dart';
import 'package:foryou_music/providers/settings_controller.dart';
import 'package:foryou_music/providers/shell_controller.dart';
import 'package:foryou_music/providers/yoru_controller.dart';
import 'package:foryou_music/services/library_repository.dart';
import 'package:foryou_music/services/lyrics/lyrics_service.dart';
import 'package:foryou_music/services/room/finder.dart' hide Finder;
import 'package:foryou_music/services/room/goods.dart';
import 'package:foryou_music/services/room/session.dart';
import 'package:foryou_music/services/room/state.dart';
import 'package:foryou_music/services/room/wire.dart';
import 'package:foryou_music/widgets/cover_swipe.dart';
import 'package:foryou_music/widgets/notice/notice_layer.dart';
import 'package:foryou_music/widgets/room_people.dart';
import 'package:foryou_music/widgets/room_sheets.dart';
import 'package:hive_ce/hive.dart';
import 'package:provider/provider.dart';

import 'fakes/fake_engine.dart' hide song;
import 'fakes/fake_room.dart';
import 'fakes/temp_dir.dart';

const phone = Size(360, 803);
const sideways = Size(803, 360);
const desktop = Size(1280, 800);
const tallTablet = Size(800, 1280);
const smallTablet = Size(600, 960);

const titles = [
  'Harbour Lights',
  'Paper Moon',
  'Slow Train',
  'Glass Garden',
  'Second Winter',
  'Tin Roof',
];

void main() {
  late Directory dir;
  late LibraryController library;
  late CollectionsController collections;
  late SettingsController settings;
  late YoruController yoru;
  late FakeEngine engine;
  late PlayerController player;
  late NoticeController notices;
  late FakeRadio radio;
  late FakeKeeper keeper;
  late RoomController room;
  late RoomPacker packer;
  final songs = <Song>[];
  final others = <RoomSession>[];
  final l = Language.english;

  Future<void> real(WidgetTester tester, [int rounds = 4]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 160));
    }
  }

  Future<void> until(
    WidgetTester tester,
    bool Function() done,
    String what,
  ) async {
    for (var i = 0; !done(); i++) {
      if (i > 250) fail('never happened: $what');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> open(
    WidgetTester tester, {
    Size size = phone,
    double scale = 1,
    Locale locale = const Locale('en'),
    String name = 'Raka',
  }) async {
    Language.current = Language.english;
    await tester.runAsync(() async {
      final inter = FontLoader('Inter');
      for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
        if (!f.path.contains('Inter_')) continue;
        inter.addFont(f.readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await inter.load();
      dir = tempDir('room_page');
      Hive.init(dir.path);
      songs
        ..clear()
        ..addAll([
          for (final (i, title) in titles.indexed)
            Song(
              id: 's$i',
              title: title,
              artist: 'Artist $i',
              album: 'Album ${i ~/ 2}',
              durationMs: 200000,
              uri: (File(
                '${dir.path}/$i.mp3',
              )..writeAsBytesSync(List.filled(200000, 7))).uri.toString(),
              sourceId: 's',
              lastPlayedMs: 1000 - i,
            ),
        ]);
      final repo = await LibraryRepository.open();
      await repo.putSongs(songs);
      library = LibraryController(repo);
      collections = await CollectionsController.open();
      settings = await SettingsController.open();
      yoru = await YoruController.create();
      await yoru.markIntroSeen();
    });
    engine = FakeEngine();
    player = PlayerController(engine, recordPlay: (_) async {});
    notices = NoticeController();
    radio = FakeRadio();
    keeper = FakeKeeper(name);
    final lyrics = LyricsService(embedded: (_) async => null);
    room = RoomController(
      player: player,
      settings: settings,
      notices: notices,
      lyrics: lyrics,
      songById: library.songById,
      recordPlay: (_) async {},
      keeper: keeper,
      makePlayer: FakeVoice.new,
      coversDir: Directory('${dir.path}/covers'),
      port: 0,
      radio: radio,
      coverFile: (_) => null,
    );
    packer = RoomPacker(wordsOf: (_) async => null, coverFile: (_) => null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    const inset = FakeViewPadding(top: 24, bottom: 16);
    tester.view
      ..padding = inset
      ..viewPadding = inset;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider.value(value: lyrics),
          ChangeNotifierProvider.value(value: yoru),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: collections),
          ChangeNotifierProvider<SettingsController?>.value(value: settings),
          ChangeNotifierProvider<SettingsController>.value(value: settings),
          ChangeNotifierProvider(create: (_) => ShellController()),
          ChangeNotifierProvider.value(value: notices),
          ChangeNotifierProvider.value(value: player),
          ChangeNotifierProvider.value(value: room),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const MainWrapper(),
          builder: (context, child) => NoticeLayer(child: child!),
        ),
      ),
    );
    await real(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.runAsync(() async {
      await room.leave();
      for (final other in others) {
        await other.close();
      }
    });
    others.clear();
    await tester.pumpWidget(const SizedBox());
    room.dispose();
    var closed = false;
    Hive.close().then((_) => closed = true);
    for (var i = 0; !closed; i++) {
      if (i > 500) fail('Hive did not close');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(() async => dir.deleteSync(recursive: true));
  }

  Future<void> page(WidgetTester tester) async {
    RoomPage.open(tester.element(find.byType(MainWrapper)));
    await real(tester, 5);
    expect(find.byType(RoomPage), findsOneWidget);
  }

  Future<void> openRoom(WidgetTester tester) async {
    await tester.runAsync(room.open);
    await real(tester);
    expect(room.inside, isTrue);
  }

  Future<int> door(WidgetTester tester) async =>
      readAddress((await tester.runAsync(room.addresses))!.single)!.port;

  Future<RoomAsk> knock(WidgetTester tester, String name) async {
    final port = await door(tester);
    late RoomAsk ask;
    await tester.runAsync(() async {
      ask = RoomAsk(name, '127.0.0.1', port);
      ask.answer.ignore();
    });
    await until(
      tester,
      () => room.knocks.any((k) => k.name == cleanName(name)),
      '$name knocks',
    );
    return ask;
  }

  Future<RoomSession> friend(WidgetTester tester, String name) async {
    final ask = await knock(tester, name);
    room.answer(room.knocks.single.id, true);
    final guest = (await tester.runAsync(() => ask.answer))!;
    others.add(guest);
    guest.onState = (state) {
      if (state.waiting) guest.ready(state.version);
    };
    await real(tester);
    return guest;
  }

  Future<RoomHost> away(WidgetTester tester, String name) async {
    final host = (await tester.runAsync(() => RoomHost.open(name, port: 0)))!;
    others.add(host);
    return host;
  }

  Future<void> give(
    WidgetTester tester,
    RoomSession from,
    List<Song> songs,
  ) async {
    await tester.runAsync(() async {
      from.share([
        for (final song in songs) (await packer.pack(song, from.me))!,
      ]);
    });
    await until(
      tester,
      () => songs.every((s) => room.lineup.any((e) => e.song.title == s.title)),
      'songs of ${from.me} arrive',
    );
  }

  FoundRoom near(RoomHost host, {int people = 2, String title = ''}) =>
      FoundRoom(
        RoomCard(
          id: 'near-${host.name}',
          name: host.name,
          port: host.port,
          people: people,
          who: 'BS',
          title: title,
          artist: title.isEmpty ? '' : 'Someone',
        ),
        '127.0.0.1',
        0,
      );

  testWidgets('the lobby searches only while it can be seen', (tester) async {
    await open(tester);
    expect(keeper.calls, isEmpty);
    expect(radio.finders, isEmpty);
    await page(tester);
    expect(keeper.calls, ['listen true']);
    expect(radio.finders.single.closed, isFalse);
    expect(find.text(l.roomNone), findsOneWidget);
    expect(find.text('Raka'), findsOneWidget);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    final binding = tester.binding;
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(radio.finders.single.closed, isTrue);
    expect(keeper.calls, ['listen true', 'listen false']);
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await real(tester);
    expect(radio.finders, hasLength(2));
    expect(radio.finders.last.closed, isFalse);

    await tester.binding.handlePopRoute();
    await real(tester, 5);
    expect(find.byType(RoomPage), findsNothing);
    expect(radio.finders.last.closed, isTrue);
    expect(RoomPage.shown, isNull);
    await close(tester);
  });

  testWidgets('without Wi-Fi the lobby says so', (tester) async {
    await open(tester);
    radio.own = [];
    await page(tester);
    expect(find.text(l.roomOffline), findsOneWidget);
    expect(find.text(l.roomNone), findsNothing);
    await close(tester);
  });

  testWidgets('a nearby room can be entered and the wait can be cancelled', (
    tester,
  ) async {
    await open(tester);
    final host = await away(tester, 'Bima');
    await page(tester);
    radio.show([near(host, title: 'Slow Train')]);
    await real(tester);
    expect(find.byType(RoomFoundCard), findsOneWidget);
    expect(find.text(l.roomOf('Bima')), findsOneWidget);
    expect(find.text('Slow Train · Someone'), findsOneWidget);
    expect(find.text(l.roomPeople(2)), findsOneWidget);

    await tester.tap(find.text(l.roomEnter));
    await until(tester, () => host.knocks.isNotEmpty, 'the knock arrives');
    expect(host.knocks.single.name, 'Raka');
    expect(find.text(l.roomAsking('Bima')), findsOneWidget);
    expect(find.byType(RoomFoundCard), findsNothing);
    await tester.tap(find.text(l.cancel));
    await until(tester, () => host.knocks.isEmpty, 'the knock is withdrawn');
    expect(room.phase, RoomPhase.outside);
    expect(keeper.calls.last, 'rest');
    expect(find.byType(RoomFoundCard), findsOneWidget);

    await tester.tap(find.text(l.roomEnter));
    await until(tester, () => host.knocks.isNotEmpty, 'the second knock');
    host.knocks.single.accept();
    await until(tester, () => room.inside, 'inside');
    expect(find.text(l.roomOf('Bima')), findsOneWidget);
    expect(find.text('Bima, You', findRichText: true), findsOneWidget);
    expect(find.text(l.roomEmptyTitle), findsOneWidget);
    expect(find.byTooltip(l.roomLeave), findsOneWidget);
    expect(find.byTooltip(l.roomClose), findsNothing);
    await tester.tap(find.byTooltip(l.roomLeave));
    await until(tester, () => !room.inside, 'left without a question');
    await real(tester);
    expect(find.text(l.roomHeadline), findsOneWidget);
    await close(tester);
  });

  testWidgets('a typed address leads to the room, a wrong one is caught', (
    tester,
  ) async {
    await open(tester);
    final host = await away(tester, 'Bima');
    await page(tester);
    await tester.tap(find.text(l.roomNotShown));
    await real(tester);
    await tester.enterText(find.byType(TextField), '8.8.8.8');
    await tester.tap(find.text(l.roomEnter));
    await tester.pump();
    expect(find.text(l.roomUnreachable), findsOneWidget);
    await tester.enterText(find.byType(TextField), '127.0.0.1:${host.port}');
    await tester.pump();
    expect(find.text(l.roomUnreachable), findsNothing);
    await tester.tap(find.text(l.roomEnter));
    await until(tester, () => host.knocks.isNotEmpty, 'the knock arrives');
    host.knocks.single.refuse();
    await until(tester, () => room.phase == RoomPhase.outside, 'refused');
    expect(notices.current?.message, l.roomRefused('Bima'));
    await close(tester);
  });

  testWidgets('the name is asked once and shown to others', (tester) async {
    await open(tester);
    await page(tester);
    await tester.tap(find.text('Raka'));
    await real(tester);
    await tester.enterText(find.byType(TextField), 'Dapur');
    await tester.tap(find.text(l.save));
    await until(tester, () => room.myName == 'Dapur', 'the new name');
    await real(tester);
    expect(find.text('Dapur'), findsOneWidget);
    await openRoom(tester);
    expect(room.members.single.name, 'Dapur');
    await close(tester);
  });

  testWidgets('the opener is asked about every knock, on any page', (
    tester,
  ) async {
    await open(tester);
    await openRoom(tester);
    expect(find.byType(RoomPage), findsNothing);
    final first = await knock(tester, 'Bima');
    expect(find.text(l.roomKnock('Bima')), findsOneWidget);
    expect(find.text(l.roomKnockBody('Bima')), findsOneWidget);
    await tester.tap(find.text(l.roomAccept));
    final guest = (await tester.runAsync(() => first.answer))!;
    others.add(guest);
    await until(tester, () => room.members.length == 2, 'Bima is in');
    expect(find.text(l.roomKnockBody('Bima')), findsNothing);

    final second = await knock(tester, 'Sari');
    second.cancel();
    await until(tester, () => room.knocks.isEmpty, 'Sari gives up');
    await real(tester);
    expect(find.text(l.roomKnockBody('Sari')), findsNothing);

    await knock(tester, 'Dina');
    await tester.tapAt(const Offset(180, 40));
    await real(tester);
    expect(find.text(l.roomKnockBody('Dina')), findsNothing);
    expect(room.knocks, hasLength(1));
    await page(tester);
    expect(find.text(l.roomKnock('Dina')), findsOneWidget);
    await tester.tap(find.text(l.roomRefuse));
    await until(tester, () => room.knocks.isEmpty, 'Dina is refused');
    expect(room.members, hasLength(2));
    await close(tester);
  });

  testWidgets('songs are shared, credited and taken back', (tester) async {
    await open(tester);
    await page(tester);
    await tester.tap(find.text(l.roomOpen));
    await until(tester, () => room.inside, 'the room is open');
    final guest = await friend(tester, 'Bima');
    await tester.tap(find.text(l.roomShare));
    await real(tester);
    expect(find.byType(ShareSheet), findsOneWidget);
    final rows = tester.widgetList<ShareRow>(find.byType(ShareRow)).toList();
    expect([for (final r in rows) r.song.title], titles.take(rows.length));

    await tester.enterText(find.byType(TextField), 'garden');
    await tester.pump();
    expect(find.byType(ShareRow), findsOneWidget);
    await tester.tap(find.text('Glass Garden'));
    await until(tester, () => room.lineup.length == 1, 'the first song');
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'tin');
    await tester.pump();
    await tester.tap(find.text('Tin Roof'));
    await until(tester, () => room.lineup.length == 2, 'the second song');
    await tester.tap(find.text('Tin Roof').last);
    await until(tester, () => room.lineup.length == 1, 'taken back');
    await tester.binding.handlePopRoute();
    await real(tester);

    await give(tester, guest, [songs[1], songs[2]]);
    expect(find.text('Artist 3 · ${l.roomFromYou}'), findsOneWidget);
    expect(find.text('Artist 1'), findsOneWidget);
    expect(find.text('Bima'), findsNWidgets(2));
    await until(tester, () => room.state.playing, 'everyone is ready');
    RoomNames names() => tester.widget<RoomNames>(find.byType(RoomNames));
    expect(names().owner, hostId);
    expect(names().people, hasLength(2));
    expect(find.text('You, Bima', findRichText: true), findsOneWidget);

    await tester.tap(find.byTooltip(l.next));
    await until(
      tester,
      () => player.current?.title == 'Paper Moon',
      'the next song',
    );
    expect(names().owner, guest.me);
    expect(find.text('Artist 1 · ${l.roomFrom('Bima')}'), findsOneWidget);
    await tester.drag(find.text('Slow Train'), const Offset(-300, 0));
    await until(tester, () => room.lineup.length == 1, 'swiped away');
    await until(tester, () => guest.queue.isEmpty, 'gone for Bima too');
    await close(tester);
  });

  testWidgets('a whole album or playlist goes in and out with one tap', (
    tester,
  ) async {
    await open(tester);
    await tester.runAsync(() async {
      await collections.setFavourite(['s4'], true);
      await collections.createPlaylist('Rain', songIds: ['s0', 's5', 's3']);
      await collections.createPlaylist('Nothing yet');
    });
    await page(tester);
    await openRoom(tester);
    await friend(tester, 'Bima');
    await tester.tap(find.text(l.roomShare));
    await real(tester);
    List<String> sets() => [
      for (final row in tester.widgetList<ShareSetRow>(
        find.byType(ShareSetRow),
      ))
        row.title,
    ];
    List<String> waiting() => [for (final e in room.lineup) e.song.title];
    expect(sets(), isEmpty);
    expect(find.byType(ShareRow), findsWidgets);

    await tester.tap(find.text(l.viewAlbums));
    await real(tester);
    expect(sets(), ['Album 0', 'Album 1', 'Album 2']);
    expect(find.byType(ShareRow), findsNothing);
    expect(find.text('Various Artists · ${l.songCount(2)}'), findsNWidgets(3));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tester.tap(find.text('Album 1'));
    await until(tester, () => room.lineup.length == 2, 'the album');
    expect(waiting(), ['Glass Garden', 'Slow Train']);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(notices.current, isNull);

    await tester.enterText(find.byType(TextField), 'album 2');
    await tester.pump();
    expect(sets(), ['Album 2']);
    await tester.tap(find.text('Album 2'));
    await until(tester, () => room.lineup.length == 4, 'the other album');
    await tester.tap(find.text('Album 2'));
    await until(tester, () => room.lineup.length == 2, 'taken back');
    expect(waiting(), ['Glass Garden', 'Slow Train']);

    await tester.tap(find.text(l.viewPlaylists));
    await real(tester);
    expect(sets(), isEmpty);
    expect(find.text(l.searchNothingFound('album 2')), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(sets(), [l.favourites, 'Rain']);
    await tester.tap(find.text('Rain'));
    await until(tester, () => room.lineup.length == 4, 'the playlist');
    expect(waiting(), [
      'Glass Garden',
      'Slow Train',
      'Harbour Lights',
      'Tin Roof',
    ]);
    await tester.tap(find.text('Rain'));
    await until(tester, () => room.lineup.length == 2, 'the playlist is out');
    expect(waiting(), ['Glass Garden', 'Slow Train']);
    await close(tester);
  });

  for (final (name, size, platform, names, stacked) in const [
    ('phone', phone, TargetPlatform.android, true, true),
    ('sideways phone', sideways, TargetPlatform.android, true, false),
    ('tall tablet', tallTablet, TargetPlatform.android, false, true),
    ('small tablet', smallTablet, TargetPlatform.android, false, true),
    ('tablet', desktop, TargetPlatform.android, false, false),
    ('desktop', desktop, TargetPlatform.linux, false, false),
    ('narrow window', phone, TargetPlatform.linux, false, true),
    ('low window', sideways, TargetPlatform.windows, false, false),
  ]) {
    testWidgets(
      'on a $name people are ${names ? 'names' : 'labels'}',
      (tester) async {
        await open(tester, size: size);
        await page(tester);
        await openRoom(tester);
        expect(find.text(l.roomPeopleHere(1)), findsOneWidget);
        final before = tester.getRect(find.byType(RoomCover));
        final guest = await friend(tester, 'Bima');
        expect(tester.getRect(find.byType(RoomCover)), before);
        await give(tester, guest, [songs[0], songs[2]]);
        await tester.runAsync(() => room.share([songs[1]], quiet: true));
        await until(tester, () => room.lineup.length == 3, 'the songs');
        await until(tester, () => room.state.playing, 'playing');
        await real(tester, 6);

        expect(find.byType(RoomNames), names ? findsOneWidget : findsNothing);
        expect(find.byType(RoomTags), names ? findsNothing : findsOneWidget);
        final cover = tester.getRect(find.byType(RoomCover));
        final seek = tester.getRect(find.byType(PlayerSeekBar));
        final next = tester.getRect(find.text('Paper Moon'));
        expect(seek.top >= cover.bottom, stacked);
        expect(seek.left >= cover.right, !stacked);
        expect(cover.width, greaterThan(size.shortestSide * 0.4));
        expect(seek.bottom, lessThan(next.top));
        final list = find.ancestor(
          of: find.byType(PlayerSeekBar),
          matching: find.byType(ListView),
        );
        expect(tester.getRect(list).right - seek.right, greaterThan(15));

        if (names) {
          final line = find.text('You, Bima', findRichText: true);
          expect(line, findsOneWidget);
          expect(tester.getRect(line).bottom, lessThanOrEqualTo(cover.top));
          final sender = tester.getRect(find.text(l.roomYou));
          expect(sender.center.dy, closeTo(next.bottom, 10));
          expect(sender.right, closeTo(seek.right, 24));
          expect(find.text('Artist 1'), findsOneWidget);
        } else {
          final tags = find.byType(RoomTags);
          Finder tag(String name) =>
              find.descendant(of: tags, matching: find.text(name));
          Color? color(String name) =>
              DefaultTextStyle.of(tester.element(tag(name))).style.color;
          expect(tester.getRect(tags).bottom, lessThanOrEqualTo(cover.top));
          expect(color('Bima'), Colors.black);
          expect(color(l.roomYou), Colors.white);
          expect(find.text('Artist 1 · ${l.roomFromYou}'), findsOneWidget);
          await tester.runAsync(() async => player.next());
          await until(
            tester,
            () => room.state.song?.title == 'Paper Moon',
            'the own song',
          );
          await real(tester, 6);
          expect(color('Bima'), Colors.white);
          expect(color(l.roomYou), Colors.black);
          await tester.tap(tag('Bima'));
          await real(tester);
          expect(find.byType(PeopleSheet), findsOneWidget);
          await tester.binding.handlePopRoute();
          await real(tester);
          await tester.runAsync(guest.close);
          await until(tester, () => room.members.length == 1, 'Bima leaves');
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));
          expect(tag('Bima'), findsNothing);
          expect(tag(l.roomYou), findsOneWidget);
        }
        await close(tester);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets('a guest leads with any song', (tester) async {
    await open(tester);
    final host = await away(tester, 'Bima');
    host.onState = (state) {
      if (state.waiting) host.ready(state.version);
    };
    await page(tester);
    radio.show([near(host)]);
    await real(tester);
    await tester.tap(find.text(l.roomEnter));
    await until(tester, () => host.knocks.isNotEmpty, 'the knock arrives');
    host.knocks.single.accept();
    await until(tester, () => room.inside, 'inside');
    await give(tester, host, [songs[0]]);
    await tester.runAsync(() => room.share([songs[4]], quiet: true));
    await until(tester, () => room.lineup.length == 2, 'both songs');
    await until(tester, () => room.state.playing, 'playing');
    expect(player.mayLead, isTrue);
    expect(find.byTooltip(l.next), findsOneWidget);

    await tester.tap(find.byTooltip(l.pause));
    await until(tester, () => !host.state.running, 'paused for everyone');
    expect(room.hushed, isFalse);
    await until(tester, () => !player.isPlaying, 'paused here too');
    await tester.runAsync(() async => host.lead('play'));
    await until(tester, () => player.isPlaying, 'the opener goes on');
    expect(notices.current?.message, l.roomPlayedBy('Bima'));
    await tester.runAsync(() async => host.lead('pause'));
    await until(tester, () => !player.isPlaying, 'the opener pauses');
    expect(notices.current?.message, l.roomPausedBy('Bima'));
    await tester.tap(find.byTooltip(l.play));
    await until(tester, () => host.state.running, 'the guest goes on');
    await real(tester);
    await tester.tap(find.text(songs[4].title).last);
    await until(
      tester,
      () => host.state.song?.title == songs[4].title,
      'the guest picks from the queue',
    );
    notices.dismiss(notices.current?.id ?? 0);
    await real(tester);
    await tester.tap(find.byTooltip(l.roomLeave));
    await real(tester);
    expect(find.text(l.roomLeaveTitle), findsOneWidget);
    await tester.tap(find.text(l.cancel));
    await real(tester);
    expect(room.inside, isTrue);
    await close(tester);
  });

  testWidgets('people can be removed and sheets close with the room', (
    tester,
  ) async {
    await open(tester);
    await page(tester);
    await openRoom(tester);
    await friend(tester, 'Bima');
    final sari = await friend(tester, 'Sari');
    await tester.tap(find.text(l.roomYours));
    await real(tester);
    expect(find.byType(PeopleSheet), findsOneWidget);
    expect(find.text('Raka (${l.roomYou})'), findsOneWidget);
    expect(find.byTooltip(l.roomRemove), findsNWidgets(2));
    expect(find.textContaining('192.168.1.5'), findsOneWidget);
    await tester.tap(find.byTooltip(l.roomRemove).last);
    await real(tester);
    expect(find.text(l.roomRemoveTitle('Sari')), findsOneWidget);
    await tester.tap(find.text(l.roomRemove).last);
    await until(tester, () => room.members.length == 2, 'Sari is out');
    await until(tester, () => sari.bye != null, 'Sari hears it');
    expect(sari.bye, RoomBye.removed);

    await tester.tap(find.text(l.roomMatch));
    await real(tester);
    expect(find.byType(PeopleSheet), findsNothing);
    expect(find.byType(MatchSheet), findsOneWidget);
    await tester.tap(find.byTooltip('+10 ms'));
    await tester.pump();
    expect(find.text('+10 ms'), findsWidgets);
    expect(settings.roomTrim, 10);
    await tester.tap(find.text(l.reset));
    await tester.pump();
    expect(settings.roomTrim, 0);
    await tester.runAsync(room.leave);
    await real(tester);
    expect(find.byType(MatchSheet), findsNothing);
    expect(find.text(l.roomHeadline), findsOneWidget);
    await close(tester);
  });

  testWidgets('closing a room with people in it is confirmed', (tester) async {
    await open(tester);
    await page(tester);
    await openRoom(tester);
    final guest = await friend(tester, 'Bima');
    await tester.tap(find.byTooltip(l.roomClose));
    await real(tester);
    expect(find.text(l.roomCloseTitle), findsOneWidget);
    await tester.tap(find.text(l.roomClose).last);
    await until(tester, () => !room.inside, 'closed');
    await until(tester, () => guest.bye != null, 'Bima hears it');
    expect(guest.bye, RoomBye.closed);
    await close(tester);
  });

  testWidgets('closing the app says goodbye first', (tester) async {
    await open(tester);
    await openRoom(tester);
    final guest = await friend(tester, 'Bima');
    RoomBye? told;
    guest.onEnd = () => told = guest.bye;
    final answer = await tester.runAsync(
      WidgetsBinding.instance.handleRequestAppExit,
    );
    expect(answer, AppExitResponse.exit);
    expect(room.inside, isFalse);
    await until(tester, () => told != null, 'Bima is told');
    expect(told, RoomBye.closed);
    await close(tester);
  });

  testWidgets('the Player follows the room and lends its corners to it', (
    tester,
  ) async {
    await open(tester);
    await player.playQueue(songs, startIndex: 5);
    await openRoom(tester);
    final guest = await friend(tester, 'Bima');
    expect(player.current?.title, 'Tin Roof');
    expect(find.text('Tin Roof'), findsWidgets);
    await give(tester, guest, [songs[0], songs[1]]);
    await until(tester, () => room.state.playing, 'playing');
    expect(player.current?.title, 'Harbour Lights');
    expect(find.text('Harbour Lights'), findsWidgets);
    MusicPlayerPage.open(tester.element(find.byType(MainWrapper)));
    await real(tester, 6);
    expect(find.byTooltip(l.shuffle), findsNothing);
    expect(find.byTooltip(l.room), findsOneWidget);
    expect(find.byTooltip(l.roomShare), findsOneWidget);
    expect(find.byTooltip(l.favourite), findsNothing);
    expect(find.text('Artist 0 · ${l.roomFrom('Bima')}'), findsWidgets);

    await tester.drag(find.byType(CoverSwipe), const Offset(-260, 0));
    await until(
      tester,
      () => player.current?.title == 'Paper Moon',
      'the swipe moves everyone on',
    );
    await until(
      tester,
      () => guest.state.song?.title == 'Paper Moon',
      'Bima hears it too',
    );
    await tester.tap(find.byTooltip(l.lyrics));
    await until(
      tester,
      () => find.text(l.noLyrics).evaluate().isNotEmpty,
      "a borrowed song does not ask for a file",
    );
    await tester.tap(find.byTooltip(l.room));
    await real(tester, 6);
    expect(find.byType(RoomPage), findsOneWidget);
    await tester.runAsync(room.leave);
    await real(tester, 5);
    expect(player.current?.title, 'Tin Roof');
    Navigator.of(tester.element(find.byType(RoomPage))).pop();
    await until(
      tester,
      () => find.text('${l.noLyrics}\n${l.noLyricsHint}').evaluate().isNotEmpty,
      'an own song does',
    );
    expect(player.queue, hasLength(6));
    await close(tester);
  });

  for (final (name, size) in const [
    ('phone', phone),
    ('low phone', Size(320, 568)),
    ('sideways phone', sideways),
    ('tall tablet', tallTablet),
    ('small tablet', smallTablet),
    ('narrow desktop', Size(900, 620)),
    ('desktop', desktop),
  ]) {
    testWidgets('long names and big text fit on a $name', (tester) async {
      await open(
        tester,
        size: size,
        scale: size.height < 400 ? 1.3 : 1.6,
        locale: const Locale('ru'),
        name: 'Александра Константиновна Рождественская',
      );
      final broken = <String>[];
      final before = FlutterError.onError;
      FlutterError.onError = (details) => broken.add('$details');
      await page(tester);
      final host = await away(tester, 'W' * 40);
      radio.show([near(host, people: 8, title: 'Очень длинное название ' * 4)]);
      await real(tester);
      await openRoom(tester);
      for (final guest in const ['WWWWWWWWWWWWWWWWWWWWWWWW', '李小龍', '🦊']) {
        await friend(tester, guest);
      }
      await tester.runAsync(() => room.share(songs.take(4).toList()));
      await until(tester, () => room.lineup.length == 4, 'the songs');
      await knock(tester, 'Максимилиан Преображенский');
      await tester.tapAt(const Offset(4, 4));
      await real(tester);
      final here = tester.element(find.byType(RoomCover));
      for (final show in [showShareSheet, showPeopleSheet, showMatchSheet]) {
        unawaited(show(here));
        await real(tester);
        if (show == showShareSheet) {
          for (final tab in ['Альбомы', 'Плейлисты']) {
            await tester.tap(find.text(tab).last);
            await real(tester);
          }
        }
        await tester.binding.handlePopRoute();
        await real(tester);
      }
      FlutterError.onError = before;
      expect(broken, isEmpty);
      await close(tester);
    });
  }
}
