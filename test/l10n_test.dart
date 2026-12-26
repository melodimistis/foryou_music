import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/l10n/l10n.dart';
import 'package:foryou_music/pages/settings/general.dart';
import 'package:foryou_music/pages/settings/help.dart';
import 'package:foryou_music/providers/notice_controller.dart';
import 'package:foryou_music/providers/settings_controller.dart';
import 'package:foryou_music/providers/update_controller.dart';
import 'package:foryou_music/providers/yoru_controller.dart';
import 'package:foryou_music/services/room/session.dart';
import 'package:foryou_music/services/search_picks.dart';
import 'package:foryou_music/services/update/update_checker.dart';
import 'package:hive_ce/hive.dart';
import 'package:provider/provider.dart';

import 'fakes/temp_dir.dart';

Map<String, dynamic> _arb(String file) =>
    jsonDecode(File('lib/l10n/$file').readAsStringSync())
        as Map<String, dynamic>;

Set<String> _holders(String text) => {
  for (final m in RegExp(r'\{(\w+)(?=\}|,\s*plural)').allMatches(text))
    m.group(1)!,
};

void main() {
  final files = [
    for (final f in Directory('lib/l10n').listSync())
      if (f.path.endsWith('.arb')) f.uri.pathSegments.last,
  ];

  test('every language has every message, with the same blanks', () {
    final en = _arb('app_en.arb');
    final keys = {
      for (final k in en.keys)
        if (!k.startsWith('@')) k,
    };
    expect(files, contains('app_id.arb'));
    for (final file in files) {
      final other = _arb(file);
      final missing = keys.where((k) => !other.containsKey(k)).toList();
      expect(missing, isEmpty, reason: '$file is missing $missing');
      for (final k in keys) {
        final text = other[k] as String;
        expect(text.trim(), isNotEmpty, reason: '$file $k is empty');
        expect(
          _holders(text),
          _holders(en[k] as String),
          reason: '$file $k uses different blanks',
        );
        expect(
          '{'.allMatches(text).length,
          '}'.allMatches(text).length,
          reason: '$file $k has unbalanced braces',
        );
      }
    }
  });

  test('phrase lists keep the same number of lines where order matters', () {
    for (final l in AppLocalizations.supportedLocales.map(
      lookupAppLocalizations,
    )) {
      expect(phraseList(l.weekdays), hasLength(7), reason: l.localeName);
      for (final theme in PickTheme.values) {
        for (final yoru in [true, false]) {
          final words = PickWords.lines(
            theme,
            yoru: yoru,
            now: DateTime(2026, 12, 19, 9),
            words: l,
          );
          expect(words.titles, isNotEmpty, reason: '${l.localeName} $theme');
          expect(words.subtitles, isNotEmpty);
        }
      }
      expect(HelpPage.groupsIn(l), hasLength(10));
    }
  });

  test('the help only teaches what this device can do', () {
    final l = lookupAppLocalizations(const Locale('en'));
    List<String> asked(TargetPlatform platform) {
      debugDefaultTargetPlatformOverride = platform;
      final list = HelpPage.groupsIn(l).first.$2.map((f) => f.question);
      final questions = list.toList();
      debugDefaultTargetPlatformOverride = null;
      return questions;
    }

    final phone = asked(TargetPlatform.android);
    expect(phone, containsAll([l.helpQ9_0, l.helpQ9_1, l.helpQ9_2]));
    expect(phone, isNot(contains(l.helpQ9_3)));
    final desktop = asked(TargetPlatform.linux);
    expect(desktop, containsAll([l.helpQ9_0, l.helpQ9_3]));
    expect(desktop, isNot(contains(l.helpQ9_1)));
    expect(desktop, isNot(contains(l.helpQ9_2)));
  });

  test('the limit of a room is the same in the help and in the code', () {
    const most = RoomHost.mostEach;
    for (final l in AppLocalizations.supportedLocales.map(
      lookupAppLocalizations,
    )) {
      for (final text in [
        l.helpA8_5,
        l.roomMineFull(most),
        l.roomSharedPart(3, 4, most),
      ]) {
        expect(text, contains('$most'), reason: l.localeName);
      }
      expect(l.roomSharedPart(3, 4, most), allOf(contains('3'), contains('4')));
      expect(
        HelpPage.groupsIn(l).expand((g) => g.$2).map((f) => f.answer),
        contains(l.helpA8_5),
        reason: l.localeName,
      );
    }
  });

  test('the device language is used unless one is chosen', () {
    expect(
      Language.resolve(null, const [Locale('id', 'ID')]),
      const Locale('id'),
    );
    expect(
      Language.resolve(null, const [Locale('fr'), Locale('id')]),
      const Locale('id'),
    );
    expect(Language.resolve(null, const [Locale('fr')]), const Locale('en'));
    expect(
      Language.resolve(const Locale('en'), const [Locale('id')]),
      const Locale('en'),
    );
    expect(Language.byCode('id')!.name, 'Bahasa Indonesia');
    expect(Language.byCode('xx'), isNull);
    expect(Language.all.map((l) => l.code), [
      'en',
      'id',
      'ru',
      'ja',
      'ko',
      'zh_Hans',
      'zh_Hant',
    ]);
    final hans = Language.byCode('zh_Hans')!.locale;
    final hant = Language.byCode('zh_Hant')!.locale;
    expect(Language.resolve(null, const [Locale('zh', 'CN')]), hans);
    expect(Language.resolve(null, const [Locale('zh')]), hans);
    expect(Language.resolve(null, const [Locale('zh', 'TW')]), hant);
    expect(Language.resolve(null, const [Locale('zh', 'HK')]), hant);
    expect(
      Language.resolve(null, const [
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ]),
      hant,
    );
    expect(
      Language.resolve(null, const [Locale('ja', 'JP')]),
      const Locale('ja'),
    );
    expect(lookupAppLocalizations(hans).navHome, '首页');
    expect(lookupAppLocalizations(hant).navHome, '首頁');
    expect(Language.wordsFor('ko').navHome, '홈');
    expect(Language.wordsFor('ru').navHome, 'Главная');
    expect(Language.wordsFor('ja').navHome, 'ホーム');
  });

  testWidgets('switching the language in General changes the app at once', (
    tester,
  ) async {
    late Directory dir;
    late SettingsController settings;
    late YoruController yoru;
    await tester.runAsync(() async {
      dir = tempDir('foryou_l10n');
      Hive.init(dir.path);
      settings = await SettingsController.open();
      yoru = await YoruController.create();
    });
    expect(settings.language, Language.system);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: yoru),
          ChangeNotifierProvider(create: (_) => NoticeController()),
          ChangeNotifierProvider(
            create: (context) => UpdateController(
              settings: settings,
              notices: context.read<NoticeController>(),
              currentVersion: () async => '1.0.0',
              checker: UpdateChecker(get: (_) async => (status: 404, body: '')),
            ),
          ),
        ],
        child: Builder(
          builder: (context) => MaterialApp(
            locale: Language.localeFor(
              context.select<SettingsController, String>((s) => s.language),
            ),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const Scaffold(body: GeneralPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Check for updates'), findsOneWidget);
    expect(find.text('Same as device'), findsOneWidget);

    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bahasa Indonesia'));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();

    expect(settings.language, 'id');
    expect(Language.current.navHome, 'Beranda');
    expect(find.text('Cek pembaruan'), findsOneWidget);
    expect(find.text('Bahasa'), findsOneWidget);
    expect(find.text('Check for updates'), findsNothing);

    await tester.runAsync(() => settings.setLanguage(Language.system));
    await tester.pumpAndSettle();
    expect(find.text('Check for updates'), findsOneWidget);
    expect(Language.current.navHome, 'Home');

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await Hive.close();
      dir.deleteSync(recursive: true);
    });
  });
}
