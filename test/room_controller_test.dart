import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/l10n/l10n.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/providers/notice_controller.dart';
import 'package:foryou_music/providers/player_controller.dart';
import 'package:foryou_music/providers/room_controller.dart';
import 'package:foryou_music/providers/settings_controller.dart';
import 'package:foryou_music/services/lyrics/lyrics_service.dart';
import 'package:foryou_music/services/room/finder.dart';
import 'package:foryou_music/services/room/goods.dart';
import 'package:foryou_music/services/room/session.dart';
import 'package:hive_ce/hive.dart';
import 'package:image/image.dart' as img;

import 'fakes/fake_engine.dart' hide song;
import 'fakes/fake_room.dart';
import 'fakes/temp_dir.dart';

Future<void> until(bool Function() done, [String what = '']) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (watch.elapsedMilliseconds > 8000) fail('never happened: $what');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Future<void> beat([int ms = 80]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

class Device {
  Device(this.dir, String name, this.settings, {bool android = false})
    : keeper = FakeKeeper(name, active: android),
      covers = Directory('${dir.path}/$name-covers') {
    player = PlayerController(engine, recordPlay: (id) async => plays.add(id));
    lyrics = LyricsService(embedded: (_) async => null);
    room = RoomController(
      player: player,
      settings: settings,
      notices: notices,
      lyrics: lyrics,
      songById: (id) => songs[id],
      recordPlay: (id) async => plays.add(id),
      keeper: keeper,
      makePlayer: () => voice = FakeVoice(),
      coversDir: covers,
      port: 0,
      radio: radio,
      coverFile: (key) => File('${dir.path}/$key'),
    );
  }

  final Directory dir;
  final Directory covers;
  final SettingsController settings;
  final FakeKeeper keeper;
  final engine = FakeEngine();
  final notices = NoticeController();
  final radio = FakeRadio();
  final songs = <String, Song>{};
  final plays = <String>[];
  late final PlayerController player;
  late final LyricsService lyrics;
  late final RoomController room;
  FakeVoice? voice;

  String? get told => notices.current?.message;

  Song song(
    String title, {
    int ms = 180000,
    String cover = '',
    String? lrc,
    String ext = 'flac',
  }) {
    final file = File('${dir.path}/$title.$ext')
      ..writeAsBytesSync(List.filled(200000, 7));
    if (lrc != null) File('${dir.path}/$title.lrc').writeAsStringSync(lrc);
    return songs[title] = Song(
      id: title,
      title: title,
      titleFromFile: false,
      artist: 'Artist $title',
      uri: file.uri.toString(),
      sourceId: 's',
      durationMs: ms,
      coverKey: cover,
    );
  }

  Future<void> close() async {
    await room.leave();
    room.dispose();
    player.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late SettingsController settings;
  final devices = <Device>[];

  setUp(() async {
    dir = tempDir('room_controller');
    Hive.init(dir.path);
    settings = await SettingsController.open();
    Language.current = Language.english;
  });

  tearDown(() async {
    for (final device in devices.reversed) {
      await device.close();
    }
    devices.clear();
    await Hive.close();
    dir.deleteSync(recursive: true);
  });

  Device device(String name, {bool android = false}) {
    final device = Device(dir, name, settings, android: android);
    devices.add(device);
    return device;
  }

  Future<Device> opener() async {
    final host = device('Raka');
    await beat(1);
    await host.room.open();
    expect(host.room.phase, RoomPhase.inside);
    return host;
  }

  Future<int> doorOf(Device host) async =>
      readAddress((await host.room.addresses()).single)!.port;

  Future<Device> friend(Device host, String name, {int? port}) async {
    final people = host.room.members.length;
    final guest = device(name);
    await beat(1);
    final asked = guest.room.knock('127.0.0.1', port ?? await doorOf(host));
    expect(guest.room.phase, RoomPhase.asking);
    await until(() => host.room.knocks.isNotEmpty, 'a knock');
    expect(host.room.knocks.single.name, name);
    host.room.answer(host.room.knocks.single.id, true);
    await asked;
    expect(guest.room.phase, RoomPhase.inside);
    await until(() => guest.room.members.length == people + 1, 'the people');
    return guest;
  }

  Uint8List picture(int side) => img.encodePng(
    img.fill(
      img.Image(width: side, height: side),
      color: img.ColorRgb8(90, 90, 90),
    ),
  );

  test('a shared song appears with its cover and lyrics on the other '
      'device', () async {
    File('${dir.path}/art').writeAsBytesSync(picture(400));
    final host = await opener();
    final guest = await friend(host, 'Bima');
    expect(guest.room.name, 'Raka');
    expect([for (final m in host.room.members) m.name], ['Raka', 'Bima']);

    final own = guest.song(
      'Magnets',
      cover: 'art',
      lrc: '[00:01.00]one\n[00:05.00]two',
    );
    await guest.player.playQueue([own, guest.song('Other')]);
    expect(guest.told, Language.english.roomShared('"Magnets"'));

    await until(() => host.player.onStage, 'the song on the opener');
    await until(() => guest.player.onStage, 'the song on the guest');
    final seen = host.player.current!;
    expect(seen.title, 'Magnets');
    expect(seen.borrowed, isTrue);
    expect(host.player.queue, hasLength(1));
    expect(guest.player.current, own);
    expect(guest.player.current!.borrowed, isFalse);
    expect(host.room.ownerOf(seen)!.name, 'Bima');

    await until(() => host.player.current!.hasCover, 'the cover');
    final key = host.player.current!.coverKey;
    final art = RoomPacker.artId('art');
    expect(key, 'room-$art');
    expect(
      File('${host.covers.path}/$art').readAsBytesSync(),
      File('${dir.path}/art').readAsBytesSync(),
    );
    final lyrics = await host.lyrics.load(host.player.current!);
    expect([for (final l in lyrics!.lines) l.text], ['one', 'two']);

    await until(() => host.voice!.inSong && guest.voice!.inSong, 'music');
    expect(host.player.isPlaying, isTrue);
    expect(guest.voice!.opened.last.scheme, 'file');
    expect(host.voice!.opened.last.scheme, 'http');
  });

  test('the own queue rests during the room and is back afterwards', () async {
    final host = device('Raka');
    final a = host.song('a');
    final b = host.song('b');
    await host.player.playQueue([a, b]);
    await beat(5);
    expect(host.player.isPlaying, isTrue);
    await host.room.open();
    expect(host.player.sharing, isTrue);
    expect(host.player.onStage, isFalse);
    expect(host.player.current, a);

    final c = host.song('c');
    final d = host.song('d');
    await host.player.playCollection([c, d, a]);
    await until(() => host.player.onStage, 'the stage');
    expect(host.player.current, c);
    expect(host.player.queue, [c, d, a]);
    expect(host.player.shuffle, isFalse);
    expect(host.player.hasNext, isTrue);
    expect(host.player.nextSong, d);

    await host.player.next();
    await until(() => host.player.current == d, 'the next song');
    host.player.removeAt(1);
    await until(() => host.player.queue.length == 1, 'one song less');

    await host.room.leave();
    expect(host.player.sharing, isFalse);
    expect(host.player.current, a);
    expect(host.player.queue, [a, b]);
    expect(host.player.isPlaying, isFalse);
  });

  test('anyone pauses and starts the room, and the others are told', () async {
    final l = Language.english;
    final host = await opener();
    final guest = await friend(host, 'Bima');
    await host.room.share([host.song('a'), host.song('b')]);
    await until(
      () => host.voice!.inSong && guest.voice!.inSong,
      'both playing',
    );
    expect(guest.player.mayLead, isTrue);
    expect(guest.player.mayJump, isTrue);

    await host.player.pause();
    await until(() => !guest.voice!.playing, 'the opener pauses');
    expect(guest.told, l.roomPausedBy('Raka'));
    await guest.player.play();
    await until(() => host.voice!.playing, 'the guest goes on');
    expect(host.told, l.roomPlayedBy('Bima'));
    expect(guest.told, l.roomPausedBy('Raka'));

    await until(() => guest.player.isPlaying, 'the guest hears it');
    await guest.player.pause();
    await until(() => !host.voice!.playing, 'the guest pauses');
    expect(guest.room.hushed, isFalse);
    expect(host.told, l.roomPausedBy('Bima'));

    await guest.player.seek(const Duration(seconds: 30));
    expect(host.player.position, const Duration(seconds: 30));
    expect(host.told, l.roomMovedBy('Bima'));
    await guest.player.jumpTo(1);
    await until(() => host.player.current!.title == 'b', 'the pick');
    expect(host.told, l.roomPickedBy('Bima'));
  });

  test('without a connection a pause is only for that device', () async {
    final host = await opener();
    final door = await doorOf(host);
    final links = <Socket>[];
    final proxy = await ServerSocket.bind('127.0.0.1', 0);
    var cut = false;
    proxy.listen((near) async {
      if (cut) return near.destroy();
      final far = await Socket.connect('127.0.0.1', door);
      links.addAll([near, far]);
      near.listen(far.add, onError: (_) {}, onDone: far.destroy);
      far.listen(near.add, onError: (_) {}, onDone: near.destroy);
      near.done.ignore();
      far.done.ignore();
    });
    final guest = await friend(host, 'Bima', port: proxy.port);
    await host.room.share([host.song('a')]);
    await until(
      () => host.voice!.inSong && guest.voice!.inSong,
      'both playing',
    );
    cut = true;
    for (final link in links) {
      link.destroy();
    }
    await until(() => guest.room.away, 'the cut');
    expect(guest.player.mayLead, isFalse);
    await guest.player.pause();
    await until(() => !guest.voice!.playing, 'quiet on the guest');
    expect(guest.room.hushed, isTrue);
    expect(host.player.isPlaying, isTrue);
    cut = false;
    await until(() => !guest.room.away, 'the way back');
    await guest.player.play();
    await until(() => guest.voice!.playing, 'back in the room');
    expect(guest.room.hushed, isFalse);
    expect(host.player.isPlaying, isTrue);
    await proxy.close();
  });

  test('when the opener leaves, the guest is told and nothing stays', () async {
    File('${dir.path}/art').writeAsBytesSync(picture(300));
    final host = await opener();
    final guest = await friend(host, 'Bima');
    await host.room.share([host.song('a', cover: 'art')]);
    await until(() => guest.player.current?.hasCover ?? false, 'the cover');
    expect(guest.covers.listSync(), hasLength(1));

    final voice = guest.voice!;
    await host.room.leave();
    await until(() => !guest.room.inside, 'the end');
    expect(guest.room.phase, RoomPhase.outside);
    expect(guest.told, Language.english.roomClosed('Raka'));
    expect(guest.player.current, isNull);
    await until(() => voice.disposed, 'the player is gone');
    await until(() => !guest.covers.existsSync(), 'the covers are gone');
    await until(() => guest.keeper.calls.last == 'rest', 'the service stops');
    expect(host.radio.beacons.single.closed, isTrue);
  });

  test('a refused friend is told, and a knock can be taken back', () async {
    final host = await opener();
    final guest = device('Bima');
    await beat(1);
    final door = await doorOf(host);
    final asked = guest.room.knock('127.0.0.1', door);
    await until(() => host.room.knocks.isNotEmpty, 'a knock');
    host.room.answer(host.room.knocks.single.id, false);
    await asked;
    expect(guest.room.phase, RoomPhase.outside);
    expect(guest.told, Language.english.roomRefused('Raka'));

    guest.room.knock('127.0.0.1', door).ignore();
    await until(() => host.room.knocks.isNotEmpty, 'another knock');
    guest.room.cancelKnock();
    expect(guest.room.phase, RoomPhase.outside);
    await until(() => host.room.knocks.isEmpty, 'the knock is gone');

    final nobody = await ServerSocket.bind('127.0.0.1', 0);
    final empty = nobody.port;
    await nobody.close();
    await guest.room.knock('127.0.0.1', empty);
    expect(guest.told, Language.english.roomUnreachable);
  });

  test('a song is shared once, and undo takes it back everywhere', () async {
    final host = await opener();
    final guest = await friend(host, 'Bima');
    final a = guest.song('a');
    final b = guest.song('b');
    final c = guest.song('c');
    expect(guest.room.holds(a), isFalse);
    await guest.room.share([a, b, c]);
    expect(guest.room.holds(a), isTrue);
    await until(() => host.player.queue.length == 3, 'three songs');
    await guest.room.share([b]);
    expect(guest.told, Language.english.roomAlready);
    await beat();
    expect(host.player.queue, hasLength(3));

    final d = guest.song('d');
    await guest.room.share([d]);
    await until(() => host.player.queue.length == 4, 'four songs');
    guest.notices.current!.onAction!();
    expect(guest.room.holds(d), isFalse);
    await until(() => host.player.queue.length == 3, 'three again');

    guest.room.takeBack([b]);
    await until(() => host.player.queue.length == 2, 'two');
    expect([for (final s in host.player.queue) s.title], ['a', 'c']);
    guest.room.takeBack([a]);
    await beat();
    expect(host.player.queue, hasLength(2));
    expect(guest.player.mayRemove(guest.player.queue.last), isTrue);
    expect(host.player.mayRemove(host.player.queue.last), isTrue);
    await host.room.share([host.song('e')]);
    await until(() => guest.player.queue.length == 3, 'a song by the opener');
    final [_, theirs, own] = guest.player.queue;
    expect((theirs.title, own.title), ('e', 'c'));
    expect(guest.player.mayRemove(theirs), isFalse);
    expect(guest.player.mayRemove(own), isTrue);
  });

  test('only songs that can travel are shared', () async {
    final host = await opener();
    await host.room.share([host.song('odd', ext: 'wma')]);
    expect(host.told, Language.english.roomCantShare);
    final gone = host.song('gone');
    File('${dir.path}/gone.flac').deleteSync();
    await host.room.share([gone]);
    expect(host.told, Language.english.roomCantShare);
    expect(host.player.onStage, isFalse);
  });

  test('what does not fit is told, and undo takes all of it back', () async {
    const most = RoomHost.mostEach;
    final l = Language.english;
    final host = await opener();
    final guest = await friend(host, 'Bima');
    final many = [for (var i = 0; i < most + 12; i++) guest.song('n$i')];
    await guest.room.share(many, quiet: true);
    expect(guest.told, l.roomSharedPart(most, 12, most));
    expect(guest.notices.current!.duration, const Duration(seconds: 5));
    expect(guest.notices.current!.lines, 4);
    await until(() => host.player.queue.length == most, 'the songs');
    await until(() => guest.player.queue.length == most, 'there too');
    expect(guest.room.holds(many[most - 1]), isTrue);
    expect(guest.room.holds(many[most]), isFalse);

    await guest.room.share([many[most]], quiet: true);
    await until(() => host.player.queue.length == most + 1, 'the last place');
    await until(() => guest.player.queue.length == most + 1, 'there too');
    await guest.room.share([many[most + 1]], quiet: true);
    expect(guest.told, l.roomMineFull(most));
    await host.room.share([host.song('mine'), host.song('mine too')]);
    expect(host.told, l.roomSharedMany(2));
    await until(() => host.player.queue.length == most + 3, 'the opener too');
    expect(host.player.queue[1].title, 'mine');

    final lengths = <int>{};
    void look() => lengths.add(host.player.queue.length);
    host.player.addListener(look);
    host.notices.current!.onAction!();
    await until(() => host.player.queue.length == most + 1, 'undone');
    guest.room.takeBack(many);
    expect(guest.room.holds(many[1]), isFalse);
    await until(() => host.player.queue.length == 1, 'all of it');
    host.player.removeListener(look);
    expect(lengths, {most + 1, 1});
    expect(host.player.current!.title, 'n0');
  });

  test('a long list goes on where it stopped', () async {
    const most = RoomHost.mostEach;
    final l = Language.english;
    final host = await opener();
    final list = [for (var i = 0; i < most + 9; i++) host.song('n$i')];
    List<String> titles() => [for (final s in host.player.queue) s.title];
    Future<void> skip() async {
      final before = host.player.current!.title;
      host.player.next();
      await until(() => host.player.current!.title != before, 'the next one');
    }

    await host.room.share(list, quiet: true);
    expect(host.told, l.roomSharedPart(most, 9, most));
    expect(host.room.holdsAll(list), isFalse);
    expect(host.room.holdsAll(list.take(3)), isTrue);
    await until(() => host.player.queue.length == most, 'the first songs');
    await skip();
    await skip();
    expect(titles().first, 'n2');
    expect(host.room.holds(list[0]), isFalse);
    expect(host.room.holdsAll(list.take(3)), isTrue);
    expect(host.room.holdsAll(list.take(2)), isFalse);

    await host.room.share(list, quiet: true);
    expect(host.told, l.roomSharedPart(3, 6, most));
    await until(() => host.player.queue.length == most + 1, 'three more');
    expect(titles().skip(most - 2), ['n$most', 'n${most + 1}', 'n${most + 2}']);

    host.room.takeBack(list);
    await until(() => host.player.queue.length == 1, 'the rest is out');
    expect(titles(), ['n2']);
    expect(host.room.holdsAll(list.take(3)), isTrue);
    expect(host.room.holdsAll(list.take(4)), isFalse);
    await host.room.share([list[0]]);
    expect(host.told, l.roomShared(l.quotedTitle('n0')));
    await until(() => host.player.queue.length == 2, 'a heard song again');
  });

  test('an undone album comes back whole', () async {
    final host = await opener();
    final guest = await friend(host, 'Bima');
    final album = [for (var i = 0; i < 4; i++) guest.song('n$i')];
    await guest.room.share(album);
    await until(() => host.player.queue.length == 4, 'the album');
    guest.notices.current!.onAction!();
    await until(() => !host.player.onStage, 'undone, the first song too');
    await until(() => !guest.room.holdsAll(album), 'nothing is left');
    await guest.room.share(album);
    await until(() => host.player.queue.length == 4, 'the whole album');
    expect(host.player.current!.title, 'n0');
  });

  test('songs that get through late are still the own ones', () async {
    final host = await opener();
    final door = await doorOf(host);
    final line = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(line.close);
    final held = <void Function()>[];
    var stuck = false;
    line.listen((near) async {
      final far = await Socket.connect('127.0.0.1', door);
      near.listen(far.add, onDone: far.destroy, onError: (_) => far.destroy());
      far.listen(
        (bytes) {
          void pass() => near.add(bytes);
          stuck ? held.add(pass) : pass();
        },
        onDone: near.destroy,
        onError: (_) => near.destroy(),
      );
    });
    final guest = await friend(host, 'Bima', port: line.port);
    final songs = [guest.song('a'), guest.song('b')];
    stuck = true;
    await guest.room.share(songs);
    expect(guest.room.holdsAll(songs), isTrue);
    await until(() => host.player.queue.length == 2, 'the songs');
    await beat(5200);
    expect(guest.player.onStage, isFalse);
    stuck = false;
    for (final pass in held) {
      pass();
    }
    await until(() => guest.player.queue.length == 2, 'the way back');
    expect(guest.player.queue.map((s) => s.id), ['a', 'b']);
    expect(guest.room.holdsAll(songs), isTrue);
    guest.room.takeBack(songs);
    await until(() => host.player.queue.length == 1, 'taken back');
  });

  test('an album that played to its end is shared whole again', () async {
    final host = await opener();
    final guest = await friend(host, 'Bima');
    for (final (name, someone) in [('host', host), ('guest', guest)]) {
      final album = [
        for (var i = 0; i < 3; i++)
          someone.song('$name$i', ms: i == 2 ? 2000 : 180000),
      ];
      Future<void> whole() async {
        await someone.room.share(album);
        await until(() => host.player.queue.length == 3, 'the whole album');
        expect(host.player.current!.title, album.first.title);
        await until(
          () => someone.player.current?.title == album.first.title,
          'the first one there too',
        );
        await until(() => someone.room.holdsAll(album), 'the check mark');
      }

      await whole();
      for (final song in album.skip(1)) {
        host.player.next();
        await until(() => host.player.current!.title == song.title, 'next');
        await until(
          () => someone.player.current!.title == song.title,
          'next there too',
        );
      }
      expect(someone.room.holdsAll(album), isTrue);
      await until(() => someone.room.state.running, 'the last one plays');
      await until(() => someone.voice!.inSong, 'its sound');
      someone.voice!.onEnded!();
      await until(() => someone.room.state.ended, 'the end');
      expect(someone.room.holdsAll(album), isFalse);
      await whole();
      someone.room.takeBack(album);
      await until(() => host.player.queue.length == 1, 'only what plays');
      someone.notices.current!.onAction!();
      await until(() => !host.player.onStage, 'an empty room');
    }
  });

  test('a list is shared once, without what is already there', () async {
    final l = Language.english;
    final host = await opener();
    final a = host.song('a');
    final b = host.song('b');
    final c = host.song('c');
    await host.room.share([a], quiet: true);
    expect(host.notices.current, isNull);
    await host.room.share([a, b, b, c], quiet: true);
    expect(host.notices.current, isNull);
    await until(() => host.player.queue.length == 3, 'three songs');
    await host.room.share([a, b, c], quiet: true);
    expect(host.told, l.roomAlready);
    host.room.takeBack([a, b, c]);
    await until(() => host.player.queue.length == 1, 'only what plays');
    expect(host.player.current!.title, 'a');
    await host.room.share([b]);
    expect(host.told, l.roomShared(l.quotedTitle('b')));
  });

  test(
    'a play counts once, and only on the device that owns the song',
    () async {
      final host = await opener();
      final guest = await friend(host, 'Bima');
      await host.room.share([host.song('short', ms: 3000)]);
      await until(() => host.plays.isNotEmpty, 'one play');
      await beat(400);
      expect(host.plays, ['short']);
      expect(guest.plays, isEmpty);
    },
  );

  test('the phone notification follows the room and its knocks', () async {
    final host = device('Raka', android: true);
    await beat(1);
    await host.room.open();
    expect(host.keeper.calls, ['stay Your room, 1 person, open']);
    final guest = await friend(host, 'Bima');
    expect(host.keeper.calls.last, 'stay Your room, 2 people, open');

    final binding = TestWidgetsFlutterBinding.instance;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    addTearDown(
      () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    final third = device('Sari');
    await beat(1);
    final asked = third.room.knock('127.0.0.1', await doorOf(host));
    await until(() => host.keeper.calls.last.startsWith('knock'), 'the call');
    expect(host.keeper.calls.last, 'knock Sari wants to join');
    host.keeper.onAnswer!(host.room.knocks.single.id, true);
    await asked;
    expect(host.keeper.calls, contains('answered'));
    expect(host.keeper.calls.last, 'stay Your room, 3 people, open');

    host.room.remove(guest.room.me);
    await until(() => !guest.room.inside, 'removed');
    expect(guest.told, Language.english.roomRemoved('Raka'));
    host.keeper.onLeave!();
    expect(host.room.inside, isFalse);
    expect(host.keeper.calls.last, isNot('rest'));
    await until(() => host.keeper.calls.last == 'rest', 'the goodbye is out');
    await until(() => !third.room.inside, 'Sari is told');
    expect(third.told, Language.english.roomClosed('Raka'));
  });

  test('the lobby lists rooms and tells when there is no Wi-Fi', () async {
    final phone = device('Bima');
    phone.radio.own = [];
    await phone.room.look();
    await until(() => !phone.room.online, 'offline');
    phone.radio.show([
      const FoundRoom(
        RoomCard(id: 'abcd', name: 'Raka', port: 1),
        '127.0.0.1',
        0,
      ),
    ]);
    expect(phone.room.found.single.card.name, 'Raka');
    phone.room.stopLooking();
    expect(phone.room.found, isEmpty);
    expect(phone.radio.finders.single.closed, isTrue);
    expect(phone.keeper.calls, ['listen true', 'listen false']);
  });

  test('the name can be changed and is what others see', () async {
    await settings.setRoomName('Raka  \u202e<b>');
    final host = device('Phone');
    await host.room.open();
    expect(host.room.members.single.name, startsWith('Raka'));
    expect(host.room.members.single.name, isNot(contains('\u202e')));
    expect(utf8.encode(host.room.members.single.name).length, lessThan(60));
  });

  test('typed addresses stay on the local network', () {
    expect(readAddress('192.168.1.5'), (host: '192.168.1.5', port: 47810));
    expect(readAddress(' 10.0.0.2:5000 '), (host: '10.0.0.2', port: 5000));
    for (final bad in [
      '',
      '8.8.8.8',
      'example.com',
      '192.168.1.5:0',
      '192.168.1.5:99999',
      '192.168.1.5:1:2',
      '::1',
    ]) {
      expect(readAddress(bad), isNull, reason: bad);
    }
    expect(writeAddress('192.168.1.5', 47810), '192.168.1.5');
    expect(writeAddress('192.168.1.5', 50000), '192.168.1.5:50000');
  });
}
