import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:path/path.dart' as p;

import '../../models/lyrics.dart';
import '../../models/song.dart';
import 'lrc_parser.dart';

typedef EmbeddedLyricsReader = Future<String?> Function(String path);

Future<String?> readEmbeddedLyrics(String path) => Isolate.run(() {
  try {
    return readMetadata(File(path), getImage: false).lyrics;
  } catch (_) {
    return null;
  }
});

class LyricsText {
  const LyricsText(this.main, [this.translations = const {}]);

  final String main;
  final Map<String, String> translations;

  Lyrics? assemble() {
    final lyrics = parseLyrics(main);
    if (lyrics.isEmpty) return null;
    final byLanguage = <String, Lyrics>{};
    for (final MapEntry(key: language, value: raw) in translations.entries) {
      final parsed = parseLyrics(raw);
      if (parsed.synced) byLanguage[language] = parsed;
    }
    return byLanguage.isEmpty ? lyrics : attachTranslations(lyrics, byLanguage);
  }

  Uint8List pack() => utf8.encode(
    jsonEncode({
      'main': main,
      if (translations.isNotEmpty) 'more': translations,
    }),
  );

  static LyricsText? unpack(Uint8List bytes) {
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return null;
    }
    if (json is! Map) return null;
    final main = json['main'];
    final more = json['more'];
    if (main is! String) return null;
    return LyricsText(main, {
      if (more is Map)
        for (final MapEntry(:key, :value) in more.entries.take(12))
          if (key is String && value is String && key.length <= 12) key: value,
    });
  }
}

class LyricsService {
  LyricsService({EmbeddedLyricsReader? embedded})
    : _embedded = embedded ?? readEmbeddedLyrics;

  final EmbeddedLyricsReader _embedded;
  final _cache = <String, Future<Lyrics?>>{};

  Future<LyricsText?> Function(Song song)? borrow;

  Future<Lyrics?> load(Song song) =>
      _cache.putIfAbsent('${song.id}:${song.modifiedMs}', () => _load(song));

  void forgetBorrowed() =>
      _cache.removeWhere((key, _) => key.startsWith(borrowedPrefix));

  static const borrowedPrefix = 'room:';

  Future<Lyrics?> _load(Song song) async {
    final text = song.borrowed ? await borrow?.call(song) : await textOf(song);
    return text?.assemble();
  }

  Future<LyricsText?> textOf(Song song) async {
    final uri = Uri.tryParse(song.uri);
    if (uri == null || uri.scheme != 'file') return null;
    final path = uri.toFilePath();

    final files = await _sidecars(path);
    final main = await _main(path, files.main);
    if (main == null) return null;
    final translations = <String, String>{};
    for (final MapEntry(key: language, value: file)
        in files.translations.entries) {
      final raw = await _read(file);
      if (raw != null) translations[language] = raw;
    }
    return LyricsText(main, translations);
  }

  Future<String?> _main(String path, File? sidecar) async {
    if (sidecar != null) {
      final raw = await _read(sidecar);
      if (raw != null && !parseLyrics(raw).isEmpty) return raw;
    }
    final embedded = await _embedded(path);
    return embedded == null || embedded.trim().isEmpty ? null : embedded;
  }

  static final _languageTag = RegExp(r'^[a-z]{2,3}(?:[-_][a-z0-9]{2,4})?$');

  static String? languageOf(String fileName, String base) {
    final name = fileName.toLowerCase();
    final prefix = '${base.toLowerCase()}.';
    if (!name.startsWith(prefix) ||
        !name.endsWith('.lrc') ||
        name.length <= prefix.length + 4) {
      return null;
    }
    final tag = name.substring(prefix.length, name.length - 4);
    if (!_languageTag.hasMatch(tag)) return null;
    return tag.replaceAll('_', '-');
  }

  static Future<String?> _read(File file) async {
    try {
      if (await file.length() > maxLyricsLength) return null;
      return utf8.decode(await file.readAsBytes(), allowMalformed: true);
    } on FileSystemException {
      return null;
    }
  }

  static Future<({File? main, Map<String, File> translations})> _sidecars(
    String audioPath,
  ) async {
    final dir = Directory(p.dirname(audioPath));
    final base = p.basenameWithoutExtension(audioPath);
    File? main;
    final translations = <String, File>{};
    try {
      await for (final e in dir.list(followLinks: false)) {
        if (e is! File) continue;
        final name = p.basename(e.path);
        if (name.toLowerCase() == '${base.toLowerCase()}.lrc') {
          main = e;
        } else if (languageOf(name, base) case final language?) {
          translations[language] = e;
        }
      }
    } on FileSystemException {
      return (main: null, translations: const <String, File>{});
    }
    return (main: main, translations: translations);
  }
}
