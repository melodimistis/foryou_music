import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../../models/song.dart';
import '../covers/cover_store.dart';
import 'session.dart';
import 'state.dart';
import 'wire.dart';

const _widest = 4096;

Future<T?> _open<T>(
  Uint8List bytes,
  Future<T?> Function(ui.ImageDescriptor image) look,
) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? image;
  try {
    image = await ui.ImageDescriptor.encoded(buffer);
    return await look(image);
  } on Object catch (error) {
    debugPrint('Room could not read a cover: $error');
    return null;
  } finally {
    image?.dispose();
    buffer.dispose();
  }
}

Future<bool> isSafeCover(Uint8List bytes) async =>
    bytes.length <= RoomSong.largestArt &&
    await _open(
          bytes,
          (image) async =>
              image.width > 0 &&
              image.height > 0 &&
              image.width <= _widest &&
              image.height <= _widest,
        ) ==
        true;

Future<Uint8List?> shrinkCover(
  Uint8List bytes, {
  int side = 900,
  int light = 300 * 1024,
}) => _open(bytes, (image) async {
  final longest = math.max(image.width, image.height);
  if (bytes.length <= light && longest <= side * 4 ~/ 3) return bytes;
  final scale = math.min(1, side / longest);
  final codec = await image.instantiateCodec(
    targetWidth: math.max(1, (image.width * scale).round()),
    targetHeight: math.max(1, (image.height * scale).round()),
  );
  try {
    final frame = await codec.getNextFrame();
    final width = frame.image.width;
    final height = frame.image.height;
    final raw = await frame.image.toByteData();
    frame.image.dispose();
    if (raw == null) return null;
    final pixels = raw.buffer.asUint8List();
    final small = await Isolate.run(() => _jpeg(pixels, width, height));
    return small.length <= RoomSong.largestArt ? small : null;
  } finally {
    codec.dispose();
  }
});

Uint8List _jpeg(Uint8List pixels, int width, int height) => img.encodeJpg(
  img.Image.fromBytes(
    width: width,
    height: height,
    bytes: pixels.buffer,
    bytesOffset: pixels.offsetInBytes,
    numChannels: 4,
  ),
  quality: 88,
);

class RoomPacker {
  RoomPacker({required this.wordsOf, this.coverFile = CoverStore.fileFor});

  static const _keptArts = 4;

  final Future<Uint8List?> Function(Song song) wordsOf;
  final File? Function(String coverKey) coverFile;
  final _arts = <String, Future<Uint8List?>>{};

  static String artId(String coverKey) =>
      sha1.convert(utf8.encode(coverKey)).toString().substring(0, 24);

  static bool canShare(Song song) =>
      song.available &&
      !song.borrowed &&
      song.uri.startsWith('file:') &&
      RoomSong.allowed.contains(_ext(Uri.parse(song.uri).path));

  static String _ext(String path) =>
      p.extension(path).replaceFirst('.', '').toLowerCase();

  Future<RoomGoods?> pack(Song song, String owner) async {
    if (!canShare(song)) return null;
    final path = Uri.parse(song.uri).toFilePath();
    final int size;
    try {
      size = await File(path).length();
    } on FileSystemException {
      return null;
    }
    final cover = song.coverKey;
    final json = RoomSong(
      id: token(12),
      owner: owner,
      title: song.title,
      artist: song.artist,
      album: song.album,
      albumArtist: song.albumArtist,
      ms: song.durationMs,
      named: song.titleFromFile == false,
      year: song.year,
      track: song.trackNumber,
      disc: song.discNumber,
      size: size,
      ext: _ext(path),
      format: song.format,
      sampleRate: song.sampleRate,
      bitrate: song.bitrate,
      bitDepth: song.bitDepth,
      trackGain: song.trackGain,
      albumGain: song.albumGain,
      art: cover.isEmpty ? '' : artId(cover),
    ).toJson();
    final ready = RoomSong.read(json);
    if (ready == null) return null;
    return RoomGoods(
      song: ready,
      path: path,
      art: cover.isEmpty ? null : () => art(cover),
      words: () => wordsOf(song),
    );
  }

  Future<Uint8List?> art(String coverKey) {
    final old = _arts.remove(coverKey);
    final fresh = _arts[coverKey] = old ?? _shrunk(coverKey);
    while (_arts.length > _keptArts) {
      _arts.remove(_arts.keys.first);
    }
    return fresh;
  }

  Future<Uint8List?> _shrunk(String coverKey) async {
    final file = coverFile(coverKey);
    if (file == null) return null;
    try {
      return await shrinkCover(await file.readAsBytes());
    } on FileSystemException {
      return null;
    }
  }

  void clear() => _arts.clear();
}

class GuestCovers {
  GuestCovers(this.dir);

  static const most = 40;

  final Directory dir;
  final _kept = <String>{};

  bool has(String art) => _kept.contains(art);

  static String keyOf(String art) => '${CoverStore.guestPrefix}$art';

  Future<bool> keep(String art, Uint8List bytes) async {
    if (!RoomSong.isArt(art) || !await isSafeCover(bytes)) return false;
    try {
      await dir.create(recursive: true);
      await File(p.join(dir.path, art)).writeAsBytes(bytes, flush: true);
    } on FileSystemException {
      return false;
    }
    _kept.add(art);
    return true;
  }

  Future<void> only(Set<String> wanted) async {
    for (final art in _kept.difference(wanted)) {
      _kept.remove(art);
      try {
        await File(p.join(dir.path, art)).delete();
      } on FileSystemException {
        continue;
      }
    }
  }

  Future<void> clear() async {
    _kept.clear();
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      return;
    }
  }
}
