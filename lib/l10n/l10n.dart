import 'dart:ui';

import 'package:flutter/widgets.dart';

import 'gen/app_localizations.dart';

export 'gen/app_localizations.dart';

class Language {
  const Language(this.code, this.name, this.locale);

  final String code;
  final String name;
  final Locale locale;

  static const system = 'system';

  static const _known = [
    Language('en', 'English', Locale('en')),
    Language('id', 'Bahasa Indonesia', Locale('id')),
    Language('ru', 'Русский', Locale('ru')),
    Language('ja', '日本語', Locale('ja')),
    Language('ko', '한국어', Locale('ko')),
    Language(
      'zh_Hans',
      '简体中文',
      Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
    ),
    Language(
      'zh_Hant',
      '繁體中文',
      Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    ),
  ];

  static List<Language> get all => [
    for (final l in _known)
      if (AppLocalizations.supportedLocales.any((s) => _same(s, l.locale))) l,
  ];

  static Language? byCode(String code) {
    for (final l in all) {
      if (l.code == code) return l;
    }
    return null;
  }

  static bool _same(Locale a, Locale b) =>
      a.languageCode == b.languageCode &&
      (a.scriptCode == b.scriptCode ||
          (a.scriptCode == null && b.scriptCode == 'Hans'));

  static Locale? localeFor(String code) => byCode(code)?.locale;

  static AppLocalizations english = lookupAppLocalizations(const Locale('en'));

  static AppLocalizations current = english;

  static AppLocalizations wordsFor(String code, [List<Locale>? device]) =>
      lookupAppLocalizations(
        resolve(localeFor(code), device ?? PlatformDispatcher.instance.locales),
      );

  static Locale resolve(Locale? chosen, List<Locale>? device) {
    if (chosen != null) return chosen;
    final supported = AppLocalizations.supportedLocales;
    for (final d in device ?? const <Locale>[]) {
      for (final s in supported) {
        if (s.languageCode != d.languageCode) continue;
        if (s.languageCode != 'zh') return s;
        final traditional =
            d.scriptCode == 'Hant' ||
            const {'TW', 'HK', 'MO'}.contains(d.countryCode);
        return byCode(traditional ? 'zh_Hant' : 'zh_Hans')?.locale ?? s;
      }
    }
    return const Locale('en');
  }
}

extension Words on BuildContext {
  AppLocalizations get l =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      Language.english;
}

List<String> phraseList(String joined) => [
  for (final line in joined.split('\n'))
    if (line.trim().isNotEmpty) line.trim(),
];

String presetLabel(String name, AppLocalizations l) => switch (name) {
  'Flat' => l.presetFlat,
  'Bass' => l.presetBass,
  'Vocal' => l.presetVocal,
  'Treble' => l.presetTreble,
  'Late night' => l.presetLateNight,
  'Custom' => l.presetCustom,
  _ => name,
};
