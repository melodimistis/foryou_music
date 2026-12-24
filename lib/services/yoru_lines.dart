import 'dart:math';

import '../app/format.dart';
import '../l10n/l10n.dart';
import '../models/album.dart';
import '../models/playlist.dart';
import '../models/song.dart';

const yoruLineStep = Duration(minutes: 15);

DateTime quarterOf(DateTime now) => DateTime(
  now.year,
  now.month,
  now.day,
  now.hour,
  now.minute - now.minute % yoruLineStep.inMinutes,
);

int quarterSeed(DateTime now) =>
    quarterOf(now).millisecondsSinceEpoch ~/ yoruLineStep.inMilliseconds;

typedef _Situation = (String, List<String>);

class YoruLines {
  YoruLines(this.l, {required this.now});

  static const topMinPlays = 5;
  static const fewMinCount = 2;
  static const newWithin = Duration(days: 7);
  static const restAfter = Duration(days: 7);
  static const missedAfter = Duration(days: 30);
  static const editedWithin = Duration(days: 3);
  static const bigPlaylist = 10;

  final AppLocalizations l;
  final DateTime now;

  int get _nowMs => now.millisecondsSinceEpoch;

  String _choose(String place, List<_Situation> situations) {
    final live = [
      for (final s in situations)
        if (s.$2.isNotEmpty) s,
    ];
    var seed = quarterSeed(now);
    for (final c in place.codeUnits) {
      seed = (seed * 31 + c) & 0x3fffffff;
    }
    final random = Random(seed);
    final lines = live[random.nextInt(live.length)].$2;
    return lines[random.nextInt(lines.length)];
  }

  static int _plays(Iterable<Song> songs) =>
      songs.fold(0, (sum, s) => sum + s.playCount);

  static int? _lastPlayed(Iterable<Song> songs) {
    int? last;
    for (final s in songs) {
      final at = s.lastPlayedMs;
      if (at != null && (last == null || at > last)) last = at;
    }
    return last;
  }

  String songs(List<Song> songs) {
    final available = [
      for (final s in songs)
        if (s.available) s,
    ];
    final fresh = available.where((s) => s.playCount == 0).length;
    final few = available
        .where((s) => s.playCount > 0 && s.playCount <= 2)
        .length;
    Song? top;
    for (final s in available) {
      if (s.playCount >= topMinPlays &&
          (top == null || s.playCount > top.playCount)) {
        top = s;
      }
    }
    return _choose('songs', [
      ('any', phraseList(l.yoruSongsAny)),
      if (fresh >= fewMinCount)
        ('fresh', phraseList(l.yoruSongsFresh('$fresh'))),
      if (few >= fewMinCount) ('few', phraseList(l.yoruSongsFew('$few'))),
      if (top != null)
        ('top', phraseList(l.yoruSongsTop(top.title, '${top.playCount}'))),
      if (available.length >= fewMinCount)
        ('total', phraseList(l.yoruSongsTotal('${available.length}'))),
    ]);
  }

  String albums(List<Album> albums) {
    Album? fresh;
    var freshAt = 0;
    Album? top;
    var topPlays = 0;
    final years = <int, int>{};
    for (final a in albums) {
      for (final s in a.songs) {
        if (s.addedMs > freshAt) {
          freshAt = s.addedMs;
          fresh = a;
        }
      }
      final plays = _plays(a.songs);
      if (plays >= topMinPlays && plays > topPlays) {
        topPlays = plays;
        top = a;
      }
      final year = a.year;
      if (year != null) years[year] = (years[year] ?? 0) + 1;
    }
    final isNew = fresh != null && _nowMs - freshAt <= newWithin.inMilliseconds;
    int? year;
    var yearCount = 0;
    for (final e in years.entries) {
      if (e.value > yearCount) {
        year = e.key;
        yearCount = e.value;
      }
    }
    return _choose('albums', [
      ('any', phraseList(l.yoruAlbumsAny)),
      if (isNew) ('new', phraseList(l.yoruAlbumsNew(fresh.title))),
      if (top != null) ('top', phraseList(l.yoruAlbumsTop(top.title))),
      if (year != null && yearCount >= fewMinCount)
        ('year', phraseList(l.yoruAlbumsYear('$year'))),
      if (albums.length >= fewMinCount)
        ('total', phraseList(l.yoruAlbumsTotal('${albums.length}'))),
    ]);
  }

  String artists(List<Artist> artists) {
    Artist? top;
    var topPlays = 0;
    Artist? missed;
    var missedPlays = 0;
    for (final a in artists) {
      final plays = _plays(a.songs);
      if (plays < topMinPlays) continue;
      if (plays > topPlays) {
        topPlays = plays;
        top = a;
      }
      final last = _lastPlayed(a.songs);
      if (last != null &&
          _nowMs - last >= missedAfter.inMilliseconds &&
          plays > missedPlays) {
        missedPlays = plays;
        missed = a;
      }
    }
    return _choose('artists', [
      ('any', phraseList(l.yoruArtistsAny)),
      if (top != null) ('top', phraseList(l.yoruArtistsTop(top.name))),
      if (missed != null)
        ('missed', phraseList(l.yoruArtistsMissed(missed.name))),
      if (artists.length >= fewMinCount)
        ('total', phraseList(l.yoruArtistsTotal('${artists.length}'))),
    ]);
  }

  String playlists(List<Playlist> playlists, {required List<Song> favourites}) {
    if (playlists.isEmpty && favourites.isEmpty) {
      return _choose('playlists', [('none', phraseList(l.yoruPlaylistsNone))]);
    }
    Playlist? edited;
    Playlist? big;
    for (final p in playlists) {
      if (_nowMs - p.updatedMs <= editedWithin.inMilliseconds &&
          (edited == null || p.updatedMs > edited.updatedMs)) {
        edited = p;
      }
      if (p.songIds.length >= bigPlaylist &&
          (big == null || p.songIds.length > big.songIds.length)) {
        big = p;
      }
    }
    final rested = _rested(favourites);
    return _choose('playlists', [
      ('any', phraseList(l.yoruPlaylistsAny)),
      if (playlists.isEmpty) ('none', phraseList(l.yoruPlaylistsNone)),
      if (edited != null)
        ('edited', phraseList(l.yoruPlaylistsEdited(edited.name))),
      if (big != null)
        (
          'big',
          phraseList(l.yoruPlaylistsBig(big.name, '${big.songIds.length}')),
        ),
      if (rested) ('rested', phraseList(l.yoruPlaylistsRested)),
    ]);
  }

  bool _rested(List<Song> favourites) {
    if (favourites.isEmpty) return false;
    final last = _lastPlayed(favourites);
    return last == null || _nowMs - last >= restAfter.inMilliseconds;
  }

  String favourites(List<Song> newestFirst) {
    if (newestFirst.isEmpty) {
      return _choose('favourites', [
        ('empty', phraseList(l.yoruFavouritesEmpty)),
      ]);
    }
    return _choose('favourites', [
      ('any', phraseList(l.yoruFavouritesAny)),
      ('newest', phraseList(l.yoruFavouritesNewest(newestFirst.first.title))),
      if (newestFirst.length >= fewMinCount)
        ('count', phraseList(l.yoruFavouritesCount('${newestFirst.length}'))),
      if (_rested(newestFirst)) ('rested', phraseList(l.yoruFavouritesRested)),
    ]);
  }

  String missed(List<Song> shown) {
    int? oldest;
    for (final s in shown) {
      final at = s.lastPlayedMs;
      if (at != null && (oldest == null || at < oldest)) oldest = at;
    }
    final days = oldest == null
        ? 0
        : Duration(milliseconds: _nowMs - oldest).inDays;
    return _choose('missed', [
      ('any', phraseList(l.yoruMissedAny)),
      if (days >= 60)
        ('months', phraseList(l.yoruMissedMonths('${days ~/ 30}')))
      else if (days >= fewMinCount)
        ('days', phraseList(l.yoruMissedDays('$days'))),
    ]);
  }

  String usual() => _choose('usual', [
    ('any', phraseList(l.yoruUsualAny)),
    ('hour', phraseList(l.yoruUsualHour('${now.hour}'))),
  ]);

  String picks(List<String> genres) => _choose('picks', [
    if (genres.isEmpty) ('any', phraseList(l.yoruPicksAny)),
    if (genres.isNotEmpty)
      (
        'genres',
        phraseList(l.yoruPicksGenres(joinNatural(genres.take(3).toList(), l))),
      ),
  ]);
}
