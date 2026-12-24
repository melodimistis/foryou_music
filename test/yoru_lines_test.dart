import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/l10n/l10n.dart';
import 'package:foryou_music/models/album.dart';
import 'package:foryou_music/models/playlist.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/services/yoru_lines.dart';
import 'package:foryou_music/widgets/yoru_typing.dart';

final day = DateTime(2026, 12, 21);
final l = Language.english;

Song s(String id, {int plays = 0, int? lastDaysAgo, int addedDaysAgo = 400}) =>
    Song(
      id: id,
      title: 'Song $id',
      artist: 'Artist',
      uri: 'file:///$id.mp3',
      sourceId: 'x',
      playCount: plays,
      lastPlayedMs: lastDaysAgo == null
          ? null
          : day.subtract(Duration(days: lastDaysAgo)).millisecondsSinceEpoch,
      addedMs: day
          .subtract(Duration(days: addedDaysAgo))
          .millisecondsSinceEpoch,
    );

Set<String> allDay(String Function(YoruLines lines) line) => {
  for (var q = 0; q < 96; q++)
    line(YoruLines(l, now: day.add(Duration(minutes: 15 * q)))),
};

Set<String> pool(String joined) => phraseList(joined).toSet();

void main() {
  test('lines change every 15 minutes and hold inside a quarter', () {
    expect(quarterOf(DateTime(2026, 1, 1, 9, 44)), DateTime(2026, 1, 1, 9, 30));
    final songs = [s('a', plays: 9), s('b'), s('c'), s('d', plays: 1)];
    String at(int h, int m) =>
        YoruLines(l, now: DateTime(2026, 12, 21, h, m)).songs(songs);
    expect(at(9, 31), at(9, 44));
    expect(allDay((y) => y.songs(songs)).length, greaterThan(5));
  });

  test('songs: only says what is true about the library', () {
    final played = [s('a', plays: 9), s('b', plays: 4), s('c', plays: 6)];
    final said = allDay((y) => y.songs(played));
    expect(said.intersection(pool(l.yoruSongsFresh('3'))), isEmpty);
    expect(said.intersection(pool(l.yoruSongsFew('1'))), isEmpty);
    expect(said.intersection(pool(l.yoruSongsTop('Song a', '9'))), isNotEmpty);
    expect(said.any((t) => t.contains('Song c')), isFalse);

    final fresh = [s('a'), s('b'), s('c', plays: 1)];
    final saidFresh = allDay((y) => y.songs(fresh));
    expect(saidFresh.intersection(pool(l.yoruSongsFresh('2'))), isNotEmpty);
    expect(
      saidFresh.intersection(pool(l.yoruSongsTop('Song a', '0'))),
      isEmpty,
    );
  });

  test('albums: new, top and year only when they apply', () {
    final old = Album(
      id: 'o',
      title: 'Old One',
      artist: 'A',
      year: 2019,
      songs: [s('1', plays: 7)],
    );
    final recent = Album(
      id: 'n',
      title: 'New One',
      artist: 'A',
      year: 2019,
      songs: [s('2', addedDaysAgo: 2)],
    );
    final said = allDay((y) => y.albums([old, recent]));
    expect(said.intersection(pool(l.yoruAlbumsNew('New One'))), isNotEmpty);
    expect(said.intersection(pool(l.yoruAlbumsTop('Old One'))), isNotEmpty);
    expect(said.intersection(pool(l.yoruAlbumsYear('2019'))), isNotEmpty);

    final quiet = allDay((y) => y.albums([old]));
    expect(quiet.any((t) => t.contains('New One')), isFalse);
    expect(quiet.intersection(pool(l.yoruAlbumsYear('2019'))), isEmpty);
  });

  test('artists: missed means not played for a month', () {
    Artist a(String name, int last) => Artist(
      id: name,
      name: name,
      songs: [s(name, plays: 8, lastDaysAgo: last)],
      albums: const [],
    );
    final said = allDay((y) => y.artists([a('Near', 1), a('Far', 40)]));
    expect(said.intersection(pool(l.yoruArtistsMissed('Far'))), isNotEmpty);
    expect(said.intersection(pool(l.yoruArtistsMissed('Near'))), isEmpty);
  });

  test('playlists and favourites never pretend', () {
    expect(
      pool(l.yoruPlaylistsNone),
      containsAll(allDay((y) => y.playlists(const [], favourites: const []))),
    );
    final mix = Playlist(
      id: 'p',
      name: 'Night Drive',
      songIds: [for (var i = 0; i < 12; i++) '$i'],
      createdMs: 0,
      updatedMs: day.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
    );
    final fresh = [s('f', plays: 3, lastDaysAgo: 1)];
    final said = allDay((y) => y.playlists([mix], favourites: fresh));
    expect(
      said.intersection(pool(l.yoruPlaylistsEdited('Night Drive'))),
      isNotEmpty,
    );
    expect(
      said.intersection(pool(l.yoruPlaylistsBig('Night Drive', '12'))),
      isNotEmpty,
    );
    expect(said.intersection(pool(l.yoruPlaylistsRested)), isEmpty);

    expect(
      pool(l.yoruFavouritesEmpty),
      containsAll(allDay((y) => y.favourites(const []))),
    );
    final favs = [s('x', lastDaysAgo: 1), s('y', lastDaysAgo: 2)];
    final saidFavs = allDay((y) => y.favourites(favs));
    expect(
      saidFavs.intersection(pool(l.yoruFavouritesNewest('Song x'))),
      isNotEmpty,
    );
    expect(saidFavs.intersection(pool(l.yoruFavouritesRested)), isEmpty);
    final rested = allDay(
      (y) => y.favourites([s('x', lastDaysAgo: 20), s('y', lastDaysAgo: 30)]),
    );
    expect(rested.intersection(pool(l.yoruFavouritesRested)), isNotEmpty);
  });

  test('home: missed counts real days, usual says the real hour', () {
    final said = allDay(
      (y) => y.missed([s('a', lastDaysAgo: 100), s('b', lastDaysAgo: 40)]),
    );
    expect(said.intersection(pool(l.yoruMissedMonths('3'))), isNotEmpty);
    expect(said.intersection(pool(l.yoruMissedDays('100'))), isEmpty);
    final usual = YoruLines(l, now: DateTime(2026, 12, 21, 21, 10)).usual();
    expect(
      pool(l.yoruUsualAny).union(pool(l.yoruUsualHour('21'))),
      contains(usual),
    );
    expect(
      pool(l.yoruPicksGenres('Indie & Jazz')),
      containsAll(allDay((y) => y.picks(['Indie', 'Jazz']))),
    );
  });

  test('the clock wakes just after the next quarter', () {
    expect(
      QuarterBuilder.untilNext(DateTime(2026, 12, 21, 9, 14, 59)),
      const Duration(seconds: 1, milliseconds: 500),
    );
    expect(
      QuarterBuilder.untilNext(DateTime(2026, 12, 21, 9, 15)),
      const Duration(minutes: 15, milliseconds: 500),
    );
  });

  testWidgets('a new quarter rebuilds the line by itself', (tester) async {
    var now = DateTime(2026, 12, 21, 9, 14, 58);
    final seen = <DateTime>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: QuarterBuilder(
          clock: () => now,
          builder: (context, at) {
            seen.add(quarterOf(at));
            return const SizedBox();
          },
        ),
      ),
    );
    now = DateTime(2026, 12, 21, 9, 15, 1);
    await tester.pump(const Duration(seconds: 3));
    expect(seen, [DateTime(2026, 12, 21, 9), DateTime(2026, 12, 21, 9, 15)]);
  });

  Future<void> typing(WidgetTester tester, String text, {bool still = false}) =>
      tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TypingText(text, style: const TextStyle()),
          ),
        ),
      );

  String shown(WidgetTester tester) =>
      tester.widget<Text>(find.byType(Text)).textSpan!.toPlainText();

  testWidgets('a changed line erases, then types itself in', (tester) async {
    await typing(tester, 'first line');
    expect(shown(tester), 'first line');

    await typing(tester, 'a brand new line');
    await tester.pump(const Duration(milliseconds: 70));
    final erasing = shown(tester);
    expect(erasing, endsWith(TypingText.caret));
    expect(
      'first line'.startsWith(erasing.replaceAll(TypingText.caret, '')),
      isTrue,
    );

    final (erase, type) = TypingText.timing('first line', 'a brand new line');
    await tester.pump(erase + type ~/ 2 - const Duration(milliseconds: 70));
    final half = shown(tester).replaceAll(TypingText.caret, '');
    expect('a brand new line'.startsWith(half), isTrue);
    expect(half.length, inInclusiveRange(4, 12));

    await tester.pumpAndSettle();
    expect(shown(tester), 'a brand new line');
  });

  testWidgets('reduced motion swaps the line at once', (tester) async {
    await typing(tester, 'first line', still: true);
    await typing(tester, 'second line', still: true);
    expect(shown(tester), 'second line');
    expect(tester.hasRunningAnimations, isFalse);
  });
}
