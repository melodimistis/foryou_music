import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/services/search_picks.dart';

final now = DateTime(2026, 12, 21, 21, 15);
int daysAgo(int d) => now.subtract(Duration(days: d)).millisecondsSinceEpoch;

Song s(
  String id, {
  int plays = 0,
  int? lastDaysAgo,
  String genre = '',
  String artist = 'A',
  int? year,
  bool available = true,
}) => Song(
  id: id,
  title: id,
  artist: artist,
  uri: 'file:///m/$id.mp3',
  sourceId: 's',
  playCount: plays,
  lastPlayedMs: lastDaysAgo == null ? null : daysAgo(lastDaysAgo),
  genre: genre,
  year: year,
  available: available,
);

void main() {
  test('nothing to recommend from a tiny library', () {
    expect(searchPick([s('a'), s('b')], now: now, yoru: true), isNull);
  });

  test(
    'same quarter hour gives the same pick, words filled in, never empty',
    () {
      final songs = [
        for (var i = 0; i < 6; i++) s('p$i', plays: 5, genre: 'Indie Pop'),
        for (var i = 0; i < 5; i++) s('n$i', plays: 1, year: 2019),
      ];
      final a = searchPick(songs, now: now, yoru: true)!;
      final b = searchPick(
        songs,
        now: now.add(const Duration(minutes: 10)),
        yoru: true,
      )!;
      expect(a.title, b.title);
      expect(a.songs.map((x) => x.id), b.songs.map((x) => x.id));
      expect(a.title.contains('{x}') || a.subtitle.contains('{x}'), isFalse);
      expect(a.songs.length, inInclusiveRange(searchPickMinSongs, 8));
    },
  );

  test('picks change across hours and cover every theme', () {
    final songs = [
      for (var i = 0; i < 6; i++)
        s('g$i', plays: 5, lastDaysAgo: 1, genre: 'Jazz', artist: 'B'),
      for (var i = 0; i < 5; i++) s('f$i', year: 2001),
      for (var i = 0; i < 5; i++) s('d$i', plays: 1, lastDaysAgo: 2),
      for (var i = 0; i < 5; i++) s('v$i', plays: 9, lastDaysAgo: 30),
    ];
    final seen = <PickTheme>{};
    for (var h = 0; h < 24 * 6; h++) {
      final pick = searchPick(
        songs,
        now: now.add(Duration(hours: h)),
        yoru: h.isEven,
        lastPlayed: songs.first,
        favouriteIds: [for (var i = 0; i < 5; i++) 'v$i'],
      )!;
      seen.add(pick.theme);
      expect(pick.title, isNot(contains('{x}')));
      expect(pick.subtitle, isNot(contains('{x}')));
      expect(pick.songs.every((x) => x.available), isTrue);
    }
    expect(seen, PickTheme.values.toSet());
  });

  test('each theme takes only the songs it is about', () {
    final songs = [
      for (var i = 0; i < 4; i++) s('new$i'),
      for (var i = 0; i < 4; i++) s('once$i', plays: 1, lastDaysAgo: 1),
      s('gone', available: false),
      s('skip'),
    ];
    for (var h = 0; h < 48; h++) {
      final pick = searchPick(
        songs,
        now: now.add(Duration(hours: h)),
        yoru: false,
        skipped: {'skip'},
      )!;
      final ids = pick.songs.map((x) => x.id);
      expect(ids, isNot(contains('gone')));
      expect(ids, isNot(contains('skip')));
      switch (pick.theme) {
        case PickTheme.fresh:
          expect(ids.every((id) => id.startsWith('new')), isTrue);
        case PickTheme.deepCuts:
          expect(ids.every((id) => id.startsWith('once')), isTrue);
        default:
          fail('unexpected ${pick.theme}');
      }
    }
  });

  test('yoru avoids the genres home already shows when it can', () {
    final songs = [
      for (var i = 0; i < 5; i++) s('r$i', plays: 3, genre: 'Rock'),
      for (var i = 0; i < 5; i++) s('j$i', plays: 1, genre: 'Jazz'),
    ];
    for (var h = 0; h < 48; h++) {
      final pick = searchPick(
        songs,
        now: now.add(Duration(hours: h)),
        yoru: true,
        likedGenres: ['rock'],
      );
      if (pick?.theme == PickTheme.genre) {
        expect(pick!.songs.every((x) => x.genre == 'Jazz'), isTrue);
      }
    }
  });

  test('every theme has words for yoru on and off, at every time', () {
    for (final theme in PickTheme.values) {
      for (final yoru in [true, false]) {
        for (var h = 0; h < 24; h += 3) {
          final words = PickWords.lines(
            theme,
            yoru: yoru,
            now: DateTime(2026, 12, 19 + h % 2, h),
          );
          expect(words.titles.length, greaterThanOrEqualTo(3));
          expect(words.subtitles.length, greaterThanOrEqualTo(3));
        }
      }
    }
  });
}
