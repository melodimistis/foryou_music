class LyricWord {
  const LyricWord(this.time, this.text);

  final Duration time;
  final String text;
}

class LyricLine {
  const LyricLine(
    this.time,
    this.text, {
    this.words = const [],
    this.extra = const [],
    this.romaji,
    this.translation,
    this.translations = const {},
    this.voice = 0,
  });

  final Duration time;
  final String text;
  final List<LyricWord> words;
  final List<String> extra;
  final String? romaji;
  final String? translation;
  final Map<String, String> translations;
  final int voice;

  bool get isGap => text.trim().isEmpty;

  String? translationIn(String key) =>
      key == Lyrics.fileTranslation ? translation : translations[key];

  LyricLine copyWith({
    List<LyricWord>? words,
    String? translation,
    Map<String, String>? translations,
    List<String>? extra,
  }) => LyricLine(
    time,
    text,
    words: words ?? this.words,
    extra: extra ?? this.extra,
    romaji: romaji,
    translation: translation ?? this.translation,
    translations: translations ?? this.translations,
    voice: voice,
  );
}

class Lyrics {
  const Lyrics({this.lines = const [], this.plain = ''});

  static const fileTranslation = '';

  final List<LyricLine> lines;
  final String plain;

  List<String> get translationKeys {
    final keys = <String>{};
    var own = false;
    for (final l in lines) {
      if (l.translation != null) own = true;
      keys.addAll(l.translations.keys);
    }
    return [if (own) fileTranslation, ...keys.toList()..sort()];
  }

  String? pickTranslation(String? chosen, String appLanguage) {
    final keys = translationKeys;
    if (keys.isEmpty) return null;
    if (chosen != null && keys.contains(chosen)) return chosen;
    for (final want in languageTags(appLanguage)) {
      if (keys.contains(want)) return want;
    }
    return keys.first;
  }

  static List<String> languageTags(String appLanguage) =>
      switch (appLanguage.toLowerCase().replaceAll('_', '-')) {
        'zh-hans' || 'zh' => const ['zh-hans', 'zh-cn', 'zh-sg', 'zh'],
        'zh-hant' => const ['zh-hant', 'zh-tw', 'zh-hk', 'zh-mo'],
        final code => [code],
      };

  bool get synced => lines.isNotEmpty;
  bool get isEmpty => lines.isEmpty && plain.trim().isEmpty;
  bool get wordSynced => lines.any((l) => l.words.isNotEmpty);
  bool get hasTranslation =>
      lines.any((l) => l.translation != null || l.translations.isNotEmpty);
  bool get hasRomaji => lines.any((l) => l.romaji != null);

  int indexAt(Duration position) {
    var lo = 0, hi = lines.length - 1, found = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (lines[mid].time <= position) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return found;
  }
}
