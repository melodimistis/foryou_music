import 'dart:convert';

import 'package:flutter/widgets.dart';

String cleanText(String text, int longest) {
  final plain = text
      .replaceAll(
        RegExp('[\u0000-\u001f\u007f\u202a-\u202e\u2066-\u2069]'),
        ' ',
      )
      .trim();
  return plain.length > longest ? plain.substring(0, longest).trim() : plain;
}

String cleanName(String name) {
  final plain = cleanText(name, 40);
  return plain.isEmpty ? '?' : plain;
}

bool _isId(Object? id) =>
    id is String && RegExp(r'^[a-z0-9]{4,32}$').hasMatch(id);

@immutable
class RoomSong {
  const RoomSong({
    required this.id,
    required this.owner,
    required this.title,
    required this.size,
    required this.ext,
    this.artist = '',
    this.album = '',
    this.albumArtist = '',
    this.ms = 0,
    this.named = true,
    this.year,
    this.track,
    this.disc,
    this.format = '',
    this.sampleRate,
    this.bitrate,
    this.bitDepth,
    this.trackGain,
    this.albumGain,
    this.art = '',
  });

  static const allowed = {'flac', 'mp3', 'm4a', 'aac', 'ogg', 'opus', 'wav'};
  static const largest = 2 * 1024 * 1024 * 1024;
  static const largestArt = 1536 * 1024;
  static const largestWords = 1024 * 1024;
  static const _longest = 160;
  static const _heaviest = 3 * 1024;
  static const _day = 24 * 60 * 60 * 1000;

  final String id;
  final String owner;
  final String title;
  final String artist;
  final String album;
  final String albumArtist;
  final int ms;
  final bool named;
  final int? year;
  final int? track;
  final int? disc;
  final int size;
  final String ext;
  final String format;
  final int? sampleRate;
  final int? bitrate;
  final int? bitDepth;
  final double? trackGain;
  final double? albumGain;
  final String art;

  bool get light => utf8.encode(jsonEncode(toJson())).length <= _heaviest;

  RoomSong of(String owner) => RoomSong(
    id: id,
    owner: owner,
    title: title,
    artist: artist,
    album: album,
    albumArtist: albumArtist,
    ms: ms,
    named: named,
    year: year,
    track: track,
    disc: disc,
    size: size,
    ext: ext,
    format: format,
    sampleRate: sampleRate,
    bitrate: bitrate,
    bitDepth: bitDepth,
    trackGain: trackGain,
    albumGain: albumGain,
    art: art,
  );

  static RoomSong? read(Object? json, {String? owner}) {
    if (json is! Map) return null;
    final id = json['id'];
    final from = owner ?? json['owner'];
    final size = json['size'];
    final ext = json['ext'];
    if (!_isId(id) || !_isId(from)) return null;
    if (size is! int || size <= 0 || size > largest) return null;
    if (ext is! String || !allowed.contains(ext)) return null;
    String text(String key, [int longest = _longest]) {
      final value = json[key];
      return value is String ? cleanText(value, longest) : '';
    }

    int? number(String key, int most) {
      final value = json[key];
      return value is int && value >= 0 && value <= most ? value : null;
    }

    double? gain(String key) {
      final value = json[key];
      return value is num && value.isFinite && value.abs() <= 60
          ? value.toDouble()
          : null;
    }

    final title = text('title');
    if (title.isEmpty) return null;
    final art = json['art'];
    final song = RoomSong(
      id: id as String,
      owner: from as String,
      title: title,
      artist: text('artist'),
      album: text('album'),
      albumArtist: text('albumArtist'),
      ms: number('ms', _day) ?? 0,
      named: json['named'] == true,
      year: number('year', 9999),
      track: number('track', 9999),
      disc: number('disc', 999),
      size: size,
      ext: ext,
      format: text('format', 16),
      sampleRate: number('rate', 1 << 24),
      bitrate: number('bitrate', 1 << 30),
      bitDepth: number('depth', 64),
      trackGain: gain('trackGain'),
      albumGain: gain('albumGain'),
      art: art is String && isArt(art) ? art : '',
    );
    return song.light ? song : null;
  }

  static bool isArt(String art) => RegExp(r'^[0-9a-f]{16,64}$').hasMatch(art);

  Map<String, Object?> toJson() => {
    'id': id,
    'owner': owner,
    'title': title,
    if (artist.isNotEmpty) 'artist': artist,
    if (album.isNotEmpty) 'album': album,
    if (albumArtist.isNotEmpty) 'albumArtist': albumArtist,
    if (ms > 0) 'ms': ms,
    if (named) 'named': true,
    'year': ?year,
    'track': ?track,
    'disc': ?disc,
    'size': size,
    'ext': ext,
    if (format.isNotEmpty) 'format': format,
    'rate': ?sampleRate,
    'bitrate': ?bitrate,
    'depth': ?bitDepth,
    'trackGain': ?trackGain,
    'albumGain': ?albumGain,
    if (art.isNotEmpty) 'art': art,
  };

  static List<RoomSong> readAll(Object? json, {String? owner, int most = 100}) {
    if (json is! List) return const [];
    final seen = <String>{};
    return [
      for (final item in json.take(most))
        if (RoomSong.read(item, owner: owner) case final song?
            when seen.add(song.id))
          song,
    ];
  }
}

@immutable
class RoomMember {
  const RoomMember({required this.id, required this.name, this.away = false});

  final String id;
  final String name;
  final bool away;

  String get initial => initialOf(name);

  static String initialOf(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return '?';
    return clean.characters.first.toUpperCase();
  }

  static RoomMember? read(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    if (!_isId(id) || name is! String) return null;
    return RoomMember(
      id: id as String,
      name: cleanName(name),
      away: json['away'] == true,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    if (away) 'away': true,
  };

  RoomMember gone(bool away) => RoomMember(id: id, name: name, away: away);
}

@immutable
class RoomState {
  const RoomState({
    this.version = 0,
    this.song,
    this.playing = false,
    this.waiting = false,
    this.ended = false,
    this.position = 0,
    this.at = 0,
  });

  final int version;
  final RoomSong? song;
  final bool playing;
  final bool waiting;
  final bool ended;
  final int position;
  final int at;

  bool get running => playing || waiting;

  int positionAt(int room) =>
      playing && room > at ? position + room - at : position;

  RoomState numbered(int version) => RoomState(
    version: version,
    song: song,
    playing: playing,
    waiting: waiting,
    ended: ended,
    position: position,
    at: at,
  );

  static RoomState? read(Object? json) {
    if (json is! Map) return null;
    final version = json['version'];
    final position = json['position'];
    final at = json['at'];
    if (version is! int || position is! int || at is! int) return null;
    if (version < 0 || position < 0) return null;
    final song = json['song'];
    final read = song == null ? null : RoomSong.read(song);
    if (song != null && read == null) return null;
    final has = read != null;
    final playing = has && json['playing'] == true;
    return RoomState(
      version: version,
      song: read,
      playing: playing,
      waiting: has && !playing && json['waiting'] == true,
      ended: has && !playing && json['ended'] == true,
      position: position,
      at: at,
    );
  }

  Map<String, Object?> toJson() => {
    'version': version,
    'song': song?.toJson(),
    'playing': playing,
    if (waiting) 'waiting': true,
    if (ended) 'ended': true,
    'position': position,
    'at': at,
  };
}
