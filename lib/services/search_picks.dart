import 'dart:math';

import '../models/song.dart';
import 'greetings.dart';
import 'home_picks.dart';
import 'library_index.dart';
import 'yoru_lines.dart';
import '../l10n/l10n.dart';

enum PickTheme { genre, artist, fresh, deepCuts, year, favourites }

class SearchPick {
  const SearchPick({
    required this.theme,
    required this.title,
    required this.subtitle,
    required this.songs,
  });

  final PickTheme theme;
  final String title;
  final String subtitle;
  final List<Song> songs;
}

const searchPickLimit = 8;
const searchPickMinSongs = 4;
const deepCutMaxPlays = 2;
const favouriteRestDays = 7;

SearchPick? searchPick(
  Iterable<Song> songs, {
  required DateTime now,
  required bool yoru,
  Song? lastPlayed,
  List<String> favouriteIds = const [],
  List<String> likedGenres = const [],
  Set<String> skipped = const {},
  int limit = searchPickLimit,
  AppLocalizations? words,
}) {
  final pool = [
    for (final s in songs)
      if (s.available && !skipped.contains(s.id)) s,
  ]..sort((a, b) => a.id.compareTo(b.id));
  if (pool.length < searchPickMinSongs) return null;

  final random = Random(quarterSeed(now));
  final options = <(PickTheme, String, List<Song>)>[];

  final genre = _genreChoice(
    pool,
    likedGenres: yoru ? likedGenres : const [],
    random: random,
  );
  if (genre != null) options.add((PickTheme.genre, genre.$1, genre.$2));

  final artist = lastPlayed?.artist.trim() ?? '';
  if (artist.isNotEmpty) {
    final more = [
      for (final s in pool)
        if (s.artist.trim() == artist && s.id != lastPlayed!.id) s,
    ];
    if (more.length >= searchPickMinSongs - 1) {
      options.add((PickTheme.artist, artist, more));
    }
  }

  final fresh = [
    for (final s in pool)
      if (s.playCount == 0) s,
  ];
  if (fresh.length >= searchPickMinSongs) {
    options.add((PickTheme.fresh, '', fresh));
  }

  final deep = [
    for (final s in pool)
      if (s.playCount > 0 && s.playCount <= deepCutMaxPlays) s,
  ];
  if (deep.length >= searchPickMinSongs) {
    options.add((PickTheme.deepCuts, '', deep));
  }

  final years = <int, List<Song>>{};
  for (final s in pool) {
    final y = s.year;
    if (y != null && y > 0) (years[y] ??= []).add(s);
  }
  final richYears = [
    for (final e in years.entries)
      if (e.value.length >= searchPickMinSongs) e,
  ]..sort((a, b) => a.key.compareTo(b.key));
  if (richYears.isNotEmpty) {
    final y = richYears[random.nextInt(richYears.length)];
    options.add((PickTheme.year, '${y.key}', y.value));
  }

  final rest = now
      .subtract(const Duration(days: favouriteRestDays))
      .millisecondsSinceEpoch;
  final favs = {...favouriteIds};
  final resting = [
    for (final s in pool)
      if (favs.contains(s.id) && (s.lastPlayedMs ?? 0) < rest) s,
  ];
  if (resting.length >= searchPickMinSongs) {
    options.add((PickTheme.favourites, '', resting));
  }

  if (options.isEmpty) return null;
  final (theme, subject, picked) = options[random.nextInt(options.length)];
  final ordered = List.of(picked)..shuffle(random);
  if (theme == PickTheme.genre || theme == PickTheme.artist) {
    ordered.sort((a, b) => a.playCount.compareTo(b.playCount));
  }
  final lines = PickWords.lines(theme, yoru: yoru, now: now, words: words);
  final title = lines.titles[random.nextInt(lines.titles.length)];
  final subtitle = lines.subtitles[random.nextInt(lines.subtitles.length)];
  return SearchPick(
    theme: theme,
    title: title.replaceAll('{x}', subject),
    subtitle: subtitle.replaceAll('{x}', subject),
    songs: ordered.take(limit).toList(),
  );
}

(String, List<Song>)? _genreChoice(
  List<Song> pool, {
  required List<String> likedGenres,
  required Random random,
}) {
  final byKey = <String, List<Song>>{};
  final names = <String, String>{};
  for (final s in pool) {
    for (final g in LibraryIndex.splitGenres(s.genre)) {
      final k = genreKey(g);
      if (k.isEmpty) continue;
      (byKey[k] ??= []).add(s);
      names.putIfAbsent(k, () => g);
    }
  }
  final liked = {for (final g in likedGenres) genreKey(g)};
  final rich = [
    for (final e in byKey.entries)
      if (e.value.length >= searchPickMinSongs) e.key,
  ]..sort();
  if (rich.isEmpty) return null;
  final fresh = rich.where((k) => !liked.contains(k)).toList();
  final keys = fresh.isNotEmpty ? fresh : rich;
  final plays = {
    for (final k in keys) k: byKey[k]!.fold(0, (sum, s) => sum + s.playCount),
  };
  keys.sort((a, b) {
    final c = plays[b]!.compareTo(plays[a]!);
    return c != 0 ? c : a.compareTo(b);
  });
  final top = keys.take(4).toList();
  final key = top[random.nextInt(top.length)];
  return (names[key]!, byKey[key]!);
}

class PickWords {
  const PickWords(this.titles, this.subtitles);

  final List<String> titles;
  final List<String> subtitles;

  static PickWords lines(
    PickTheme theme, {
    required bool yoru,
    required DateTime now,
    AppLocalizations? words,
  }) {
    final l = words ?? Language.current;
    const x = '{x}';
    final (plainT, plainS, yoruT, yoruS) = switch (theme) {
      PickTheme.genre => (
        l.pickGenrePlainTitles(x),
        l.pickGenrePlainSubs(x),
        l.pickGenreYoruTitles(x),
        l.pickGenreYoruSubs(x),
      ),
      PickTheme.artist => (
        l.pickArtistPlainTitles(x),
        l.pickArtistPlainSubs(x),
        l.pickArtistYoruTitles(x),
        l.pickArtistYoruSubs(x),
      ),
      PickTheme.fresh => (
        l.pickFreshPlainTitles,
        l.pickFreshPlainSubs,
        l.pickFreshYoruTitles,
        l.pickFreshYoruSubs,
      ),
      PickTheme.deepCuts => (
        l.pickDeepCutsPlainTitles,
        l.pickDeepCutsPlainSubs,
        l.pickDeepCutsYoruTitles,
        l.pickDeepCutsYoruSubs,
      ),
      PickTheme.year => (
        l.pickYearPlainTitles(x),
        l.pickYearPlainSubs(x),
        l.pickYearYoruTitles(x),
        l.pickYearYoruSubs(x),
      ),
      PickTheme.favourites => (
        l.pickFavouritesPlainTitles,
        l.pickFavouritesPlainSubs,
        l.pickFavouritesYoruTitles,
        l.pickFavouritesYoruSubs,
      ),
    };
    if (!yoru) return PickWords(phraseList(plainT), phraseList(plainS));
    final part = switch (Greetings.partOf(now)) {
      DayPart.morning => l.pickTimeMorning,
      DayPart.afternoon => l.pickTimeAfternoon,
      DayPart.evening => l.pickTimeEvening,
      DayPart.night => l.pickTimeNight,
    };
    return PickWords(phraseList(yoruT), [
      ...phraseList(yoruS),
      ...phraseList(part),
      if (now.weekday >= DateTime.saturday) ...phraseList(l.pickTimeWeekend),
    ]);
  }
}
