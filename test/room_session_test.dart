import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart' hide Finder;
import 'package:foryou_music/services/room/feed.dart';
import 'package:foryou_music/services/room/finder.dart';
import 'package:foryou_music/services/room/pilot.dart';
import 'package:foryou_music/services/room/session.dart';
import 'package:foryou_music/services/room/state.dart';
import 'package:foryou_music/services/room/wire.dart';

import 'fakes/fake_room.dart';
import 'fakes/temp_dir.dart';

Future<void> until(bool Function() done, [String what = '']) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (watch.elapsedMilliseconds > 6000) fail('never happened: $what');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Future<void> beat([int ms = 80]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

Future<Uint8List> all(Stream<List<int>> stream) async {
  final out = BytesBuilder();
  await stream.forEach(out.add);
  return out.takeBytes();
}

void main() {
  late Directory dir;
  late File file;
  late Uint8List bytes;
  final open = <RoomSession>[];

  setUp(() async {
    dir = tempDir('room');
    final random = Random(1);
    bytes = Uint8List.fromList([
      for (var i = 0; i < 400000; i++) random.nextInt(256),
    ]);
    file = await File('${dir.path}/song.flac').writeAsBytes(bytes);
  });

  tearDown(() async {
    for (final session in open.reversed) {
      await session.close();
    }
    open.clear();
    await beat(20);
    dir.deleteSync(recursive: true);
  });

  RoomGoods goods(
    String title, {
    int ms = 0,
    Uint8List? art,
    Uint8List? words,
    String? id,
  }) => RoomGoods(
    song: RoomSong(
      id: id ?? token(12),
      owner: hostId,
      title: title,
      size: bytes.length,
      ext: 'flac',
      ms: ms,
      art: art == null ? '' : 'ab' * 12,
    ),
    path: file.path,
    art: art == null ? null : () async => art,
    words: words == null ? null : () async => words,
  );

  RoomGoods mine(RoomSession session, String title, {int ms = 0}) {
    final base = goods(title, ms: ms);
    return RoomGoods(song: base.song.of(session.me), path: base.path);
  }

  Future<RoomHost> host([String name = 'Laptop']) async {
    final host = await RoomHost.open(name, port: 0);
    open.add(host);
    return host;
  }

  Future<RoomGuest> join(RoomHost host, String name, {int? port}) async {
    final before = host.members.length;
    final ask = RoomAsk(name, '127.0.0.1', port ?? host.port);
    await until(() => host.knocks.isNotEmpty, 'a knock');
    expect(host.knocks.single.name, name);
    host.knocks.single.accept();
    final guest = await ask.answer;
    open.add(guest);
    await until(() => guest.members.length == before + 1, 'the people list');
    return guest;
  }

  void allReady(List<RoomSession> sessions) {
    for (final s in sessions) {
      s.ready(sessions.first.state.version);
    }
  }

  test('songs, covers and lyrics arrive whole in both directions', () async {
    final a = await host();
    final b = await join(a, 'Phone');
    final art = Uint8List.fromList([
      for (var i = 0; i < 150000; i++) i * 7 % 256,
    ]);
    final words = Uint8List.fromList(utf8.encode('[00:01.00]hello' * 200));
    final item = goods('Guest song', art: art, words: words);
    b.share([
      RoomGoods(
        song: item.song.of(b.me),
        path: item.path,
        art: item.art,
        words: item.words,
      ),
    ]);
    await until(() => a.state.song != null, 'the guest song');
    final song = a.state.song!;
    expect(song.owner, b.me);
    expect(a.fileOf(song), isNull);
    expect(b.fileOf(b.state.song!), file.path);
    expect(
      await all(SongFeed.pull((x, y) => a.read(song, x, y), 0, song.size)),
      bytes,
    );
    expect(await a.whole(song, RoomPart.cover), art);
    expect(await a.whole(song, RoomPart.words), words);

    a.share([goods('Host song')]);
    await until(() => b.queue.isNotEmpty, 'the host song');
    final other = b.queue.single;
    expect(
      await all(SongFeed.pull((x, y) => b.read(other, x, y), 1000, other.size)),
      bytes.sublist(1000),
    );
    expect(await b.whole(other, RoomPart.cover), isNull);
    expect(await b.whole(other, RoomPart.words), isNull);
  });

  test('a third person gets a guest song through the opener', () async {
    final a = await host();
    final b = await join(a, 'Bima');
    final c = await join(a, 'Citra');
    b.share([mine(b, 'From Bima')]);
    await until(() => c.state.song != null, 'the song');
    final song = c.state.song!;
    expect(c.memberOf(song.owner)!.name, 'Bima');
    expect(
      await all(SongFeed.pull((x, y) => c.read(song, x, y), 0, song.size)),
      bytes,
    );
  });

  test('a song starts once everyone is ready, on the same clock', () async {
    final a = await host();
    final b = await join(a, 'Phone');
    a.share([goods('One')]);
    await until(() => b.state.song != null, 'the song');
    expect(b.state.waiting, isTrue);
    a.ready(a.state.version);
    await beat();
    expect(a.state.playing, isFalse);
    b.ready(b.state.version);
    await until(() => b.state.playing, 'the start');
    await until(() => b.clock.ready, 'the clock');
    expect(b.state.at, greaterThan(b.clock.now));
    expect((b.clock.now - a.clock.now).abs(), lessThan(3000));
  });

  test('the queue goes on by itself and keeps the last song shown', () async {
    final a = await host();
    final b = await join(a, 'Phone');
    a.share([goods('One'), goods('Two')]);
    await until(() => b.queue.length == 1, 'the queue');
    expect(a.state.song!.title, 'One');
    allReady([a, b]);
    await until(() => a.state.playing, 'the start');
    a.ended(a.state.version);
    await until(() => b.state.song?.title == 'Two', 'the next song');
    expect(b.queue, isEmpty);
    allReady([a, b]);
    await until(() => a.state.playing, 'the second start');
    a.ended(a.state.version);
    await until(() => b.state.ended, 'the end');
    expect(b.state.song!.title, 'Two');
    b.share([mine(b, 'Three')]);
    await until(() => a.state.song?.title == 'Three', 'the new song');
    expect(a.state.waiting, isTrue);
  });

  test(
    'the song moves on even when nobody reports the end',
    () async {
      final a = await host();
      a.share([goods('Short', ms: 200), goods('Next')]);
      a.ready(a.state.version);
      expect(a.state.playing, isTrue);
      await until(() => a.state.song!.title == 'Short', 'still the first');
      await Future<void>.delayed(const Duration(milliseconds: 7600));
      expect(a.state.song!.title, 'Next');
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  test('anyone may lead, and the others hear who did it', () async {
    final a = await host();
    final b = await join(a, 'Bima');
    final c = await join(a, 'Citra');
    final heard = <String, List<String>>{};
    for (final (name, session) in [('a', a), ('b', b), ('c', c)]) {
      heard[name] = [];
      session.onDeed = (who, deed) =>
          heard[name]!.add('${who.name} ${deed.name}');
    }
    a.share([goods('Mine')]);
    b.share([mine(b, 'Bima one'), mine(b, 'Bima two')]);
    await until(() => c.queue.length == 2, 'the queue');
    allReady([a, b, c]);
    await until(() => c.state.playing, 'the start');
    for (final session in [a, b, c]) {
      expect(session.mayLead, isTrue);
    }

    a.lead('pause');
    await until(() => !c.state.running, 'the pause');
    c.lead('play');
    await until(() => a.state.playing && b.state.playing, 'going on');
    c.lead('play');
    c.lead('seek', 30 * 1000 * 1000);
    await until(() => b.state.position == 30 * 1000 * 1000, 'the seek');
    c.lead('next');
    await until(() => b.state.song!.title == 'Bima one', 'the skip');
    c.jump('nothere');
    c.jump(c.queue.single.id);
    await until(() => a.state.song!.title == 'Bima two', 'the pick');
    await beat();
    const deeds = [
      'Laptop pause',
      'Citra play',
      'Citra seek',
      'Citra next',
      'Citra jump',
    ];
    expect(heard['a'], deeds.skip(1));
    expect(heard['b'], deeds);
    expect(heard['c'], deeds.take(1));

    final late = await join(a, 'Dina');
    final news = <String>[];
    late.onDeed = (who, deed) => news.add(who.name);
    await until(() => late.state.song != null, 'the state');
    await beat();
    expect(news, isEmpty);
  });

  test('a guest still cannot drop or finish the song of another', () async {
    final a = await host();
    final b = await join(a, 'Bima');
    final c = await join(a, 'Citra');
    b.share([mine(b, 'Bima one'), mine(b, 'Bima two')]);
    await until(() => c.queue.length == 1, 'the queue');
    allReady([a, b, c]);
    await until(() => c.state.playing, 'the start');
    c
      ..drop([c.state.song!.id, c.queue.single.id])
      ..ended(c.state.version);
    await beat();
    expect(a.state.playing, isTrue);
    expect(a.state.song!.title, 'Bima one');
    expect(a.queue, hasLength(1));
  });

  test('a late order for the previous song is ignored', () async {
    final a = await host();
    final b = await join(a, 'Bima');
    b.share([mine(b, 'One'), mine(b, 'Two'), mine(b, 'Three')]);
    await until(() => b.queue.length == 2, 'the queue');
    b
      ..lead('next')
      ..lead('next')
      ..lead('next');
    await until(() => a.state.song!.title == 'Two', 'one skip');
    await beat();
    expect(a.state.song!.title, 'Two');
  });

  test('seeking stays inside the song', () async {
    final a = await host();
    a.share([goods('One', ms: 60000)]);
    a.ready(a.state.version);
    a.lead('seek', 30 * 1000 * 1000);
    expect(a.state.position, 30 * 1000 * 1000);
    expect(a.state.playing, isTrue);
    a.lead('seek', 1 << 50);
    expect(a.state.position, 59 * 1000 * 1000);
    a.lead('seek', -5);
    expect(a.state.position, 0);
  });

  test('songs of someone who leaves go away and the room goes on', () async {
    final a = await host();
    final b = await join(a, 'Bima');
    b.share([mine(b, 'Bima one'), mine(b, 'Bima two')]);
    await until(() => a.queue.length == 1, 'the queue');
    a.share([goods('Mine')]);
    await b.close();
    await until(() => a.members.length == 1, 'the goodbye');
    expect(a.state.song!.title, 'Mine');
    expect(a.queue, isEmpty);

    final c = await join(a, 'Citra');
    a.lead('next');
    expect(a.state.ended, isTrue);
    c.share([mine(c, 'Citra one')]);
    await until(() => a.state.song!.owner == c.me, 'the new song');
    await c.close();
    await until(() => a.state.song == null, 'nothing left');
  });

  test('the opener can remove someone', () async {
    final a = await host();
    final b = await join(a, 'Bima');
    var over = false;
    b.onEnd = () => over = true;
    a.remove(b.me);
    await until(() => over, 'the removal');
    expect(b.bye, RoomBye.removed);
    expect(a.members, hasLength(1));
    a.remove(hostId);
    expect(a.members, hasLength(1));
  });

  test('refused, full and unknown programs get nothing', () async {
    final a = await host();
    final ask = RoomAsk('Someone', '127.0.0.1', a.port);
    final refused = expectLater(
      ask.answer,
      throwsA(isA<RoomRefused>().having((e) => e.why, 'why', RoomBye.refused)),
    );
    await until(() => a.knocks.isNotEmpty, 'a knock');
    a.knocks.single.refuse();
    await refused;
    expect(a.knocks, isEmpty);

    final guests = [
      for (var i = 0; i < RoomHost.mostPeople - 1; i++) await join(a, 'P$i'),
    ];
    expect(guests, hasLength(7));
    await expectLater(
      RoomAsk('Late', '127.0.0.1', a.port).answer,
      throwsA(isA<RoomRefused>().having((e) => e.why, 'why', RoomBye.full)),
    );

    final socket = await Socket.connect('127.0.0.1', a.port);
    final heard = BytesBuilder();
    final done = Completer<void>();
    socket.listen(heard.add, onDone: done.complete, onError: (_) {});
    socket.write('GET /song.flac HTTP/1.1\r\nHost: x\r\n\r\n');
    await done.future.timeout(const Duration(seconds: 5));
    expect(heard.length, 0);
    socket.destroy();
  });

  test('two refusals are enough, the same device is not asked again', () async {
    final a = await host();
    for (var i = 0; i < 2; i++) {
      final ask = RoomAsk('Again', '127.0.0.1', a.port);
      await until(() => a.knocks.isNotEmpty, 'a knock');
      a.knocks.single.refuse();
      await expectLater(ask.answer, throwsA(isA<RoomRefused>()));
    }
    await expectLater(
      RoomAsk('Again', '127.0.0.1', a.port).answer,
      throwsA(isA<RoomRefused>()),
    );
    expect(a.knocks, isEmpty);
  });

  test('someone who gives up waiting disappears from the door', () async {
    final a = await host();
    final ask = RoomAsk('Someone', '127.0.0.1', a.port);
    String? waited;
    ask.onWait = (room) => waited = room;
    await until(() => a.knocks.isNotEmpty && waited != null, 'a knock');
    expect(waited, 'Laptop');
    ask.cancel();
    await until(() => a.knocks.isEmpty, 'the door is free');
    await expectLater(ask.answer, throwsA(isA<RoomRefused>()));
  });

  test('a guest can only fetch songs of the room, in small parts', () async {
    final a = await host();
    final b = await join(a, 'Phone');
    a.share([goods('One'), goods('Two'), goods('Three')]);
    await until(() => b.queue.length == 2, 'the queue');
    RoomSong fake(String id) =>
        RoomSong(id: id, owner: hostId, title: 'x', size: 10, ext: 'flac');
    await expectLater(b.read(fake('/etc/passwd'), 0, 10), throwsException);
    await expectLater(b.read(fake('abcd1234'), 0, 10), throwsException);
    await expectLater(
      b.read(b.state.song!, 0, chunkBytes + 1),
      throwsException,
    );
    expect(await b.read(b.queue.first, 0, 10), bytes.sublist(0, 10));
    await expectLater(b.read(b.queue.last, 0, 10), throwsException);
  });

  test('a huge or broken message only closes that connection', () async {
    final a = await host();
    final b = await join(a, 'Phone');
    Future<bool> dropped(List<int> bytes) async {
      final socket = await Socket.connect('127.0.0.1', a.port);
      final done = Completer<void>();
      socket.listen((_) {}, onDone: done.complete, onError: (_) {});
      socket.add(bytes);
      final result = await done.future
          .then((_) => true)
          .timeout(const Duration(seconds: 2), onTimeout: () => false);
      socket.destroy();
      return result;
    }

    expect(await dropped([0xFF, 0xFF, 0xFF, 0xFF, 1]), isTrue);
    expect(await dropped(RoomLink.frame(1, List.filled(4096, 32))), isTrue);
    expect(await dropped(RoomLink.frame(9, List.filled(80, 0))), isTrue);
    expect(
      await dropped(RoomLink.frame(1, utf8.encode('{"t":"hello"}'))),
      isTrue,
    );
    a.share([goods('Still here')]);
    await until(() => b.state.song != null, 'the room still works');
  });

  test('strange songs and states from the network are refused', () {
    RoomSong? read(Map<String, Object?> change) => RoomSong.read({
      'id': 'abcd',
      'owner': 'host',
      'title': 't',
      'size': 1,
      'ext': 'flac',
      ...change,
    });
    expect(read({}), isNotNull);
    expect(read({'id': '../x'}), isNull);
    expect(read({'size': -1}), isNull);
    expect(read({'size': 1 << 60}), isNull);
    expect(read({'ext': 'sh'}), isNull);
    expect(read({'title': '  '}), isNull);
    expect(read({'art': '../../etc'})!.art, '');
    expect(read({'art': 'ab' * 12})!.art, 'ab' * 12);
    expect(read({'trackGain': double.infinity})!.trackGain, isNull);
    expect(read({'ms': -4})!.ms, 0);
    expect(read({'title': 'x' * 5000})!.title, hasLength(160));
    expect(read({'title': 'a\u202Eb\u0000c'})!.title, 'a b c');
    expect(
      RoomState.read({'version': 1, 'position': -5, 'at': 0, 'playing': true}),
      isNull,
    );
    expect(
      RoomState.read({
        'version': 1,
        'position': 5,
        'at': 0,
        'playing': true,
      })!.playing,
      isFalse,
    );
    expect(RoomState.read('x'), isNull);
    expect(cleanName('  a\u0000b\n'), 'a b');
    expect(cleanName(''), '?');
    expect(RoomSong.readAll([1, 'x', null]), isEmpty);
  });

  test('the heaviest batch of songs still fits in one message', () {
    final heavy = RoomSong.read({
      'id': 'abcd',
      'owner': 'host',
      'title': '漢' * 500,
      'artist': '漢' * 500,
      'album': '漢' * 500,
      'albumArtist': '漢' * 500,
      'size': 1,
      'ext': 'flac',
    })!;
    final queue = [for (var i = 0; i < RoomHost.batch; i++) heavy.toJson()];
    expect(RoomHost.batch, greaterThanOrEqualTo(RoomHost.mostEach));
    expect(
      utf8.encode(jsonEncode({'t': 'share', 'songs': queue})).length,
      lessThan(RoomLink.longestText),
    );
    final ids = [for (var i = 0; i < RoomHost.mostQueued; i++) token(12)];
    expect(
      utf8.encode(jsonEncode({'t': 'queue', 'songs': ids})).length,
      lessThan(RoomLink.longestText),
    );
  });

  test('full friends never keep someone else out', () async {
    const most = RoomHost.mostEach;
    final a = await host();
    final b = await join(a, 'Bima');
    final c = await join(a, 'Citra');
    b.share([for (var i = 0; i < 90; i++) mine(b, 'B$i')]);
    await until(() => a.queue.length >= most - 1, 'the songs of Bima');
    c.share([for (var i = 0; i < 90; i++) mine(c, 'C$i')]);
    await until(() => a.queue.length >= most * 2 - 1, 'the songs of Citra');
    b.share([mine(b, 'fits'), mine(b, 'too many')]);
    await until(() => a.queue.length >= most * 2, 'one more place');
    await beat();
    expect(a.queue, hasLength(most * 2));
    expect(a.state.song!.title, 'B0');
    expect([for (final s in a.queue) s.title], contains('fits'));
    expect([for (final s in a.queue) s.title], isNot(contains('too many')));

    a.share([goods('Mine')]);
    expect(a.queue, hasLength(most * 2 + 1));
    expect(
      [for (final s in a.queue.take(4)) s.title],
      ['C0', 'Mine', 'B1', 'C1'],
    );
    await until(() => c.queue.length == a.queue.length, 'everyone sees it');
    expect([for (final s in c.queue) s.id], [for (final s in a.queue) s.id]);
  });

  group('taking turns', () {
    List<RoomSong> line(String text) => [
      for (final (i, owner) in text.split('').indexed)
        RoomSong(id: '$owner$i', owner: owner, title: '', size: 1, ext: 'mp3'),
    ];
    String owners(List<RoomSong> songs) =>
        [for (final s in songs) s.owner].join();

    test('goes round by person and keeps the order of each person', () {
      expect(owners(takeTurns(line('AAABCB'), 'A')), 'BCABAA');
      expect(owners(takeTurns(line('AAABCB'), null)), 'ABCABA');
      expect(owners(takeTurns(line('AAABCB'), 'someone who left')), 'ABCABA');
      expect(owners(takeTurns(line('AAAA'), 'A')), 'AAAA');
      expect(takeTurns(const [], 'A'), isEmpty);
      final mixed = takeTurns(line('AAABCBAB'), 'B');
      for (final owner in ['A', 'B', 'C']) {
        final own = [
          for (final s in mixed)
            if (s.owner == owner) s.id,
        ];
        expect(own, [...own]..sort(), reason: owner);
      }
    });

    test('stays the same however often it is told', () {
      final random = Random(5);
      for (var round = 0; round < 200; round++) {
        var songs = takeTurns(
          line(
            [
              for (var i = 0; i < 1 + random.nextInt(30); i++)
                'ABCD'[random.nextInt(4)],
            ].join(),
          ),
          'A',
        );
        var playing = 'A';
        while (songs.isNotEmpty) {
          final ids = [for (final s in songs) s.id];
          expect([for (final s in takeTurns(songs, playing)) s.id], ids);
          final others = songs.any((s) => s.owner != playing);
          expect(songs.first.owner == playing, !others);
          playing = songs.first.owner;
          songs = takeTurns(songs.sublist(1), playing);
          expect([for (final s in songs) s.id], ids.sublist(1));
        }
      }
    });

    test('an album does not make the others wait', () async {
      final a = await host();
      final b = await join(a, 'Bima');
      a.share([for (var i = 1; i <= 12; i++) goods('Album $i')]);
      await until(() => b.queue.length == 11, 'the album');
      b.share([mine(b, 'Bima one'), mine(b, 'Bima two')]);
      await until(() => b.queue.length == 13, 'the songs of Bima');
      List<String> soon(RoomSession session) => [
        for (final s in session.queue.take(5)) s.title,
      ];
      const turns = ['Bima one', 'Album 2', 'Bima two', 'Album 3', 'Album 4'];
      expect(soon(a), turns);
      expect(soon(b), turns);

      final c = await join(a, 'Citra');
      expect(soon(c), turns);
      c.share([mine(c, 'Citra one')]);
      await until(() => a.queue.length == 14, 'the song of Citra');
      expect(soon(a), [
        'Bima one',
        'Citra one',
        'Album 2',
        'Bima two',
        'Album 3',
      ]);
      a.lead('next');
      expect(a.state.song!.title, 'Bima one');
      expect(soon(a).take(3), ['Citra one', 'Album 2', 'Bima two']);
      await b.close();
      await until(() => a.members.length == 2, 'Bima leaves');
      expect(a.state.song!.title, 'Citra one');
      expect(soon(a).take(3), ['Album 2', 'Album 3', 'Album 4']);
      await until(() => c.queue.length == 11, 'Citra sees it');
      expect(soon(c).first, 'Album 2');
    });
  });

  test('a picked song plays now and the turns go on after it', () async {
    final a = await host();
    final b = await join(a, 'Bima');
    a.share([for (var i = 1; i <= 4; i++) goods('Mine $i')]);
    b.share([mine(b, 'Bima one'), mine(b, 'Bima two')]);
    await until(() => b.queue.length == 5, 'the songs');
    final last = a.queue.last;
    expect(last.title, 'Mine 4');
    a.jump(last.id);
    expect(a.state.song!.title, 'Mine 4');
    const turns = ['Bima one', 'Mine 2', 'Bima two', 'Mine 3'];
    expect([for (final s in a.queue) s.title], turns);
    await until(() => b.queue.length == 4, 'Bima sees it');
    expect([for (final s in b.queue) s.title], turns);
  });

  test('a song that moves to the front is fetched before its turn', () async {
    final a = await host();
    final b = await join(a, 'Bima');
    b.onState = (state) {
      if (state.waiting) b.ready(state.version);
    };
    final pilot = RoomPilot(
      session: a,
      player: FakeVoice(),
      volumeOf: (_) => 1,
    );
    addTearDown(pilot.close);
    a.onChange = pilot.lineUp;
    a.share([goods('One'), goods('Two')]);
    await until(() => a.state.playing, 'the start');
    await beat(2200);
    final late = await File('${dir.path}/late.flac').writeAsBytes(bytes);
    b.share([RoomGoods(song: goods('Late').song.of(b.me), path: late.path)]);
    await until(() => a.queue.first.title == 'Late', 'a new next song');
    await beat(2400);
    late.deleteSync();
    final next = a.queue.first;
    expect(await a.read(next, 0, chunkBytes), bytes.sublist(0, chunkBytes));
    await expectLater(a.read(next, 5, 10), throwsException);
  });

  test('a song travels once, later only its place in the queue', () async {
    final a = await host();
    var sent = 0;
    final middle = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(middle.close);
    middle.listen((near) async {
      final far = await Socket.connect('127.0.0.1', a.port);
      near.listen(far.add, onDone: far.destroy, onError: (_) => far.destroy());
      far.listen(
        (bytes) {
          sent += bytes.length;
          near.add(bytes);
        },
        onDone: near.destroy,
        onError: (_) => near.destroy(),
      );
    });
    final b = await join(a, 'Bima', port: middle.port);
    sent = 0;
    a.share([for (var i = 0; i < 60; i++) goods('Song number $i')]);
    await until(() => b.queue.length == 59, 'the songs');
    expect(b.queue.last.title, 'Song number 59');
    final whole = sent;

    sent = 0;
    a.drop([a.queue[3].id]);
    await until(() => b.queue.length == 58, 'one less');
    await beat();
    expect(sent, lessThan(whole ~/ 4));
    expect(b.queue[3].title, 'Song number 5');

    final lengths = <int>{};
    b.onChange = () => lengths.add(b.queue.length);
    a.drop([for (final s in a.queue.skip(8)) s.id]);
    await until(() => b.queue.length == 8, 'all at once');
    expect(lengths, {8});
  });

  test('several songs go back at once, and only the own ones', () async {
    final a = await host();
    final b = await join(a, 'Bima');
    b.share([for (var i = 1; i <= 20; i++) mine(b, 'Bima $i')]);
    await until(() => b.queue.length == 19, 'the songs of Bima');
    a.share([goods('Mine'), goods('Mine too')]);
    await until(() => b.queue.length == 21, 'the songs of the opener');
    final lengths = <int>{};
    a.onChange = () => lengths.add(a.queue.length);
    b.drop([b.state.song!.id, for (final s in b.queue) s.id]);
    await until(() => a.state.song!.owner == hostId, 'the turn moves on');
    await beat();
    expect(lengths, {2, 1});
    expect(a.state.song!.title, 'Mine');
    expect(a.queue.single.title, 'Mine too');

    b.drop([a.state.song!.id, a.queue.single.id]);
    await beat();
    expect(a.state.song!.title, 'Mine');
    a.drop([a.state.song!.id, a.queue.single.id]);
    expect(a.state.song, isNull);
    await until(() => b.state.song == null, 'an empty room for Bima too');
    b.share([mine(b, 'Again')]);
    await until(() => a.state.song != null, 'the room goes on');
  });

  test('a closed room is told apart from a lost connection', () async {
    final a = await host();
    final b = await join(a, 'Phone');
    var over = false;
    b.onEnd = () => over = true;
    await a.close();
    await until(() => over, 'the end');
    expect(b.bye, RoomBye.closed);
  });

  test('a short break: the guest comes back with everything', () async {
    final a = await host();
    final wires = <Socket>[];
    final middle = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(middle.close);
    middle.listen((near) async {
      final far = await Socket.connect('127.0.0.1', a.port);
      wires.addAll([near, far]);
      near.listen(far.add, onDone: far.destroy, onError: (_) => far.destroy());
      far.listen(
        near.add,
        onDone: near.destroy,
        onError: (_) => near.destroy(),
      );
    });
    final b = await join(a, 'Phone', port: middle.port);
    var over = false;
    b.onEnd = () => over = true;
    b.share([mine(b, 'One'), mine(b, 'Two')]);
    await until(() => b.queue.length == 1, 'the queue');
    final id = b.me;
    var broke = false;
    var noticed = false;
    b.onChange = () => broke |= b.away;
    a.onChange = () => noticed |= a.members.last.away;
    for (final wire in wires) {
      wire.destroy();
    }
    await until(() => broke && noticed, 'the break');
    expect(a.members, hasLength(2));
    expect(a.queue, hasLength(1));
    await until(() => !b.away, 'the return');
    await until(() => !a.members.last.away, 'the opener sees the return');
    expect(b.me, id);
    expect(a.knocks, isEmpty);
    expect(over, isFalse);
    await until(() => b.queue.length == 1, 'the queue is sent again');
    expect(b.queue.single.title, 'Two');
    final song = a.state.song!;
    expect(await a.read(song, 0, 100), bytes.sublist(0, 100));
  });

  test('the feed serves only its secret address and knows ranges', () async {
    final feed = SongFeed();
    addTearDown(feed.close);
    final uri = await feed.add(
      'song',
      'flac',
      bytes.length,
      (x, y) async => bytes.sublist(x, y),
    );
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    Future<HttpClientResponse> get(Uri uri, [String? range]) async {
      final request = await client.getUrl(uri);
      if (range != null) request.headers.set('range', range);
      return request.close();
    }

    expect(uri.host, '127.0.0.1');
    expect(await all(await get(uri)), bytes);
    final part = await get(uri, 'bytes=1000-1999');
    expect(part.statusCode, 206);
    expect(part.headers.value('content-range'), 'bytes 1000-1999/400000');
    expect(await all(part), bytes.sublist(1000, 2000));
    final end = await get(uri, 'bytes=399990-');
    expect(await all(end), bytes.sublist(399990));
    expect((await get(uri, 'bytes=400000-')).statusCode, 416);
    expect((await get(uri.replace(path: '/guess/song.flac'))).statusCode, 404);
  });

  group('finding rooms', () {
    RoomCard card({String name = 'Laptop', String title = ''}) => RoomCard(
      id: 'room1234',
      name: name,
      port: 45678,
      people: 3,
      who: 'RBS',
      title: title,
      artist: 'Someone',
    );

    Datagram packet(Object? json, String from) => Datagram(
      Uint8List.fromList(utf8.encode(jsonEncode(json))),
      InternetAddress(from),
      47811,
    );

    test('a room on the same Wi-Fi is found with what it plays', () async {
      final beacon = await Beacon.open(() => card(title: 'Magnets'));
      final finder = await Finder.open(() {});
      addTearDown(beacon.close);
      addTearDown(finder.close);
      await until(
        () => finder.rooms.any((r) => r.card.port == 45678),
        'the room',
      );
      final found = finder.rooms.firstWhere((r) => r.card.port == 45678).card;
      expect(found.name, 'Laptop');
      expect(found.title, 'Magnets');
      expect(found.people, 3);
    });

    test('only nearby addresses count, and noise is ignored', () async {
      final finder = await Finder.open(() {});
      addTearDown(finder.close);
      final hello = {'app': roomApp, 'say': 'room', ...card().toJson()};
      finder
        ..hear(packet(hello, '8.8.8.8'))
        ..hear(packet({...hello, 'app': 'other'}, '192.168.1.4'))
        ..hear(packet({...hello, 'port': 0}, '192.168.1.4'))
        ..hear(packet([1, 2], '192.168.1.4'))
        ..hear(packet({...hello, 'name': 'x' * 2000}, '192.168.1.4'));
      expect(finder.rooms.where((r) => r.card.id == 'room1234'), isEmpty);
      finder
        ..hear(packet(hello, '192.168.1.4'))
        ..hear(packet(hello, '10.0.0.9'));
      final found = finder.rooms.where((r) => r.card.id == 'room1234');
      expect(found.single.host, '192.168.1.4');
      expect(isNearby(InternetAddress('172.16.0.1')), isTrue);
      expect(isNearby(InternetAddress('172.32.0.1')), isFalse);
      expect(isNearby(InternetAddress('100.64.0.1')), isFalse);
    });

    test('the greeting always fits in one packet', () {
      final long = card(name: '漢' * 40, title: '\u0001漢"' * 60);
      expect(long.hello().length, lessThanOrEqualTo(1400));
      expect(
        RoomCard.read(
          jsonDecode(utf8.decode(long.hello())) as Map<String, Object?>,
        )!.port,
        45678,
      );
    });

    test('a look at the door shows the card without knocking', () async {
      final a = await host();
      final art = Uint8List.fromList([1, 2, 3, 4]);
      a.card = () => {'art': base64.encode(art)};
      final seen = await lookInside('127.0.0.1', a.port);
      expect(artOfCard(seen!), art);
      expect(a.knocks, isEmpty);
      expect(artOfCard({'art': 'A' * 900000}), isNull);
      expect(artOfCard({'art': '%%%'}), isNull);
    });
  });
}
