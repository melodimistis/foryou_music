import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/models/lyrics.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/providers/collections_controller.dart';
import 'package:foryou_music/providers/player_controller.dart';
import 'package:foryou_music/providers/yoru_controller.dart';
import 'package:foryou_music/services/home_widget/home_widget_bridge.dart';
import 'package:hive_ce/hive.dart';

import 'fakes/fake_engine.dart';
import 'fakes/fake_stage.dart';
import 'fakes/temp_dir.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('zz/home_widget');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory dir;
  late FakeEngine engine;
  late PlayerController player;
  late CollectionsController collections;
  late YoruController yoru;
  late List<Map<Object?, Object?>> updates;
  late String? launch;

  const lines = Lyrics(
    lines: [
      LyricLine(Duration(seconds: 1), 'first line'),
      LyricLine(Duration(seconds: 5), 'second line'),
    ],
  );

  setUp(() async {
    dir = tempDir('foryou_home_widget');
    Hive.init(dir.path);
    engine = FakeEngine();
    player = PlayerController(engine, recordPlay: (_) async {});
    collections = await CollectionsController.open();
    yoru = await YoruController.create();
    updates = [];
    launch = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'update') {
        updates.add(call.arguments as Map<Object?, Object?>);
      }
      if (call.method == 'takeLaunchAction') return launch;
      return null;
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    player.dispose();
    await Hive.close();
    dir.deleteSync(recursive: true);
  });

  HomeWidgetBridge bridge() => HomeWidgetBridge(
    player: player,
    collections: collections,
    yoru: yoru,
    lyrics: (Song s) async => lines,
    channel: channel,
    coverPath: (key) => '/covers/$key.jpg',
  );

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('nothing playing shows the app name and a Yoru line', () async {
    final b = bridge();
    await b.start();
    await settle();
    final last = updates.last;
    expect(last['hasSong'], isFalse);
    expect(last['title'], 'ForYou Music');
    expect(last['lyric'], isNotEmpty);
    await yoru.setEnabled(false);
    await settle();
    b.dispose();
  });

  test('sends the song, the lyric line and play state once each', () async {
    final b = bridge();
    await b.start();
    await player.playQueue([song('a')]);
    await settle();
    expect(updates.last['hasSong'], isTrue);
    expect(updates.last['title'], 'Lagu a');
    expect(updates.last['playing'], isTrue);
    final before = updates.length;
    engine.emitPosition(const Duration(seconds: 2));
    await settle();
    expect(updates.last['lyric'], 'first line');
    engine.emitPosition(const Duration(seconds: 2, milliseconds: 300));
    await settle();
    expect(updates.length, before + 1);
    engine.emitPosition(const Duration(seconds: 6));
    await settle();
    expect(updates.last['lyric'], 'second line');
    b.dispose();
  });

  test('progress is sent at most every ten seconds', () async {
    final b = bridge();
    await b.start();
    await player.playQueue([song('a')]);
    await settle();
    engine.emitPosition(const Duration(seconds: 7));
    await settle();
    final count = updates.length;
    engine.emitPosition(const Duration(seconds: 8));
    await settle();
    expect(updates.length, count);
    engine.emitPosition(const Duration(seconds: 12));
    await settle();
    expect(updates.length, count + 1);
    expect(updates.last['position'], 12000);
    b.dispose();
  });

  test('widget buttons control the player and favourites', () async {
    final b = bridge();
    await b.start();
    await player.playQueue([song('a'), song('b')]);
    await settle();
    await b.handle('toggle');
    expect(player.isPlaying, isFalse);
    await b.handle('favourite');
    expect(collections.isFavourite('a'), isTrue);
    await settle();
    expect(updates.last['favourite'], isTrue);
    await b.handle('next');
    expect(player.current?.id, 'b');
    b.dispose();
  });

  test("someone else's song in a room is not marked as a favourite", () async {
    final b = bridge();
    await b.start();
    await player.playQueue([song('a')]);
    final stage = FakeStage([lent('Harbour')], remote: true);
    addTearDown(stage.dispose);
    player.enter(stage);
    await settle();
    await settle();
    expect(updates.last['title'], 'Harbour');
    await b.handle('favourite');
    expect(collections.isFavourite(player.current!.id), isFalse);
    expect(collections.isFavourite('a'), isFalse);
    await b.handle('toggle');
    expect(stage.calls, ['pause']);
    b.dispose();
  });

  test(
    'a launch from the widget resumes after the queue is restored',
    () async {
      launch = 'play';
      await player.playQueue([song('a')]);
      await player.pause();
      final b = bridge();
      await b.start(ready: Future<void>.value());
      expect(player.isPlaying, isTrue);
      b.dispose();
    },
  );
}
