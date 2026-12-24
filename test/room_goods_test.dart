import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/services/covers/cover_store.dart';
import 'package:foryou_music/services/lyrics/lyrics_service.dart';
import 'package:foryou_music/services/room/goods.dart';
import 'package:foryou_music/services/room/state.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import 'fakes/temp_dir.dart';

const me = 'abcdefgh12345678';

Uint8List picture(int width, int height, {bool noise = false}) {
  final image = img.Image(width: width, height: height);
  var seed = 7;
  for (final pixel in image) {
    seed = noise ? (seed * 1103515245 + 12345) & 0x7fffffff : pixel.x + pixel.y;
    pixel.setRgb(seed & 255, (seed >> 8) & 255, (seed >> 16) & 255);
  }
  return img.encodePng(image);
}

void main() {
  late Directory dir;

  setUp(() => dir = tempDir('foryou_goods'));
  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  File write(String name, List<int> bytes) =>
      File(p.join(dir.path, name))..writeAsBytesSync(bytes);

  Song from(File file, {String cover = ''}) => Song(
    id: p.basename(file.path),
    title: 'Harbour',
    artist: 'Bima',
    album: 'Lights',
    uri: file.uri.toString(),
    sourceId: 's',
    durationMs: 180000,
    coverKey: cover,
  );

  group('covers', () {
    test('a small cover travels as it is, a big one is made smaller', () async {
      final small = picture(300, 300);
      expect(await shrinkCover(small), same(small));
      final big = await shrinkCover(picture(1600, 1200, noise: true));
      final seen = img.decodeJpg(big!)!;
      expect((seen.width, seen.height), (900, 675));
      expect(big.length, lessThan(RoomSong.largestArt));
      expect(await shrinkCover(Uint8List.fromList([1, 2, 3])), isNull);
      expect(await shrinkCover(Uint8List(0)), isNull);
    });

    test('only real pictures of a sane size are accepted', () async {
      expect(await isSafeCover(picture(64, 64)), isTrue);
      expect(await isSafeCover(picture(4097, 1)), isFalse);
      expect(await isSafeCover(picture(1, 4097)), isFalse);
      expect(await isSafeCover(Uint8List(RoomSong.largestArt + 1)), isFalse);
      expect(await isSafeCover(utf8.encode('<svg></svg>')), isFalse);
      expect(await isSafeCover(Uint8List(0)), isFalse);
      final cut = picture(64, 64);
      expect(await isSafeCover(Uint8List.sublistView(cut, 0, 20)), isFalse);
    });

    test('guest covers live only while they are wanted', () async {
      final store = Directory(p.join(dir.path, 'guests'));
      final covers = GuestCovers(store);
      final a = 'a' * 24, b = 'b' * 24;
      expect(await covers.keep(a, picture(8, 8)), isTrue);
      expect(await covers.keep(b, picture(8, 8)), isTrue);
      expect(await covers.keep('../../evil', picture(8, 8)), isFalse);
      expect(await covers.keep('c' * 24, utf8.encode('nope')), isFalse);
      expect(covers.has('c' * 24), isFalse);
      List<String> files() =>
          [for (final f in store.listSync()) p.basename(f.path)]..sort();
      expect(files(), [a, b]);
      expect(dir.listSync(), hasLength(1));
      await covers.only({b});
      expect(files(), [b]);
      expect((covers.has(a), covers.has(b)), (false, true));
      await covers.clear();
      expect(store.existsSync(), isFalse);
      expect(covers.has(b), isFalse);
      await covers.clear();
      expect(GuestCovers.keyOf(a), '${CoverStore.guestPrefix}$a');
    });
  });

  group('packing a song', () {
    test('what others need travels, the place on the disk does not', () async {
      final cover = write('cover', picture(40, 40));
      var reads = 0;
      final packer = RoomPacker(
        wordsOf: (_) async => utf8.encode('words'),
        coverFile: (key) {
          reads++;
          return key == 'known' ? cover : null;
        },
      );
      final file = write('Harbour.FLAC', List.filled(500, 1));
      final goods = (await packer.pack(from(file, cover: 'known'), me))!;
      expect(goods.song.title, 'Harbour');
      expect(goods.song.size, 500);
      expect(goods.song.ext, 'flac');
      expect(goods.song.owner, me);
      expect(goods.song.art, RoomPacker.artId('known'));
      expect(RoomSong.isArt(goods.song.art), isTrue);
      expect(jsonEncode(goods.song.toJson()), isNot(contains(dir.path)));
      expect(jsonEncode(goods.song.toJson()), isNot(contains('known')));
      expect(await goods.art!(), cover.readAsBytesSync());
      expect(await goods.art!(), isNotNull);
      expect(reads, 1);
      expect(await goods.words!(), utf8.encode('words'));

      final again = (await packer.pack(from(file), me))!;
      expect(again.song.id, isNot(goods.song.id));
      expect(again.song.art, isEmpty);
      expect(again.art, isNull);
      expect(await packer.art('unknown'), isNull);
    });

    test('songs that cannot travel stay home', () async {
      final packer = RoomPacker(wordsOf: (_) async => null);
      final text = write('notes.txt', [1]);
      expect(RoomPacker.canShare(from(text)), isFalse);
      expect(await packer.pack(from(text), me), isNull);
      final gone = from(File(p.join(dir.path, 'gone.mp3')));
      expect(RoomPacker.canShare(gone), isTrue);
      expect(await packer.pack(gone, me), isNull);
      final empty = write('empty.mp3', const []);
      expect(await packer.pack(from(empty), me), isNull);
      for (final song in [
        from(write('a.mp3', [1])).copyWith(available: false),
        const Song(
          id: 'room:x',
          title: 'x',
          artist: '',
          uri: 'file:///x.mp3',
          sourceId: Song.roomSource,
          durationMs: 1000,
        ),
        const Song(
          id: 'c',
          title: 'x',
          artist: '',
          uri: 'content://media/1.mp3',
          sourceId: 's',
          durationMs: 1000,
        ),
      ]) {
        expect(RoomPacker.canShare(song), isFalse);
        expect(await packer.pack(song, me), isNull);
      }
    });
  });

  group('lyrics on the way', () {
    const main = '[00:01.00]Paper boats\n[00:04.00]Slowly to the sea';
    const words = LyricsText(main, {'id': '[00:01.00]Perahu kertas'});

    test('arrive with their translations', () {
      final there = LyricsText.unpack(words.pack())!;
      expect(there.main, main);
      expect(there.translations, words.translations);
      final lyrics = there.assemble()!;
      expect(
        [for (final l in lyrics.lines) l.text],
        ['Paper boats', 'Slowly to the sea'],
      );
      expect(lyrics.lines.first.translations, {'id': 'Perahu kertas'});
      expect(LyricsText.unpack(const LyricsText(main).pack())!.main, main);
    });

    test('strange ones are dropped instead of trusted', () {
      Uint8List json(Object? value) => utf8.encode(jsonEncode(value));
      for (final bytes in [
        Uint8List(0),
        Uint8List.fromList([0xff, 0xfe, 0x00]),
        utf8.encode('{"main":'),
        json(null),
        json([1]),
        json({'main': 7}),
        json({'more': <String, String>{}}),
      ]) {
        expect(LyricsText.unpack(bytes), isNull);
      }
      final odd = LyricsText.unpack(
        json({
          'main': main,
          'more': {'id': 4, 'x' * 13: 'a', 'ja': 'b'},
        }),
      )!;
      expect(odd.translations, {'ja': 'b'});
      final many = LyricsText.unpack(
        json({
          'main': main,
          'more': {for (var i = 0; i < 40; i++) 'l$i': 'a'},
        }),
      )!;
      expect(many.translations, hasLength(12));
      expect(
        LyricsText.unpack(json({'main': '', 'more': 3}))!.assemble(),
        isNull,
      );
    });
  });
}
