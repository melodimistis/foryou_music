import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/app/theme.dart';
import 'package:foryou_music/l10n/l10n.dart';
import 'package:foryou_music/models/playlist.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/pages/music_player.dart';
import 'package:foryou_music/providers/collections_controller.dart';
import 'package:foryou_music/providers/notice_controller.dart';
import 'package:foryou_music/providers/player_controller.dart';
import 'package:foryou_music/widgets/add_to_playlist_sheet.dart';
import 'package:foryou_music/widgets/app_glass.dart';
import 'package:foryou_music/widgets/bottom_navbar.dart';
import 'package:foryou_music/widgets/context_menu.dart';
import 'package:foryou_music/widgets/cover_art.dart';
import 'package:foryou_music/widgets/glass_popup.dart';
import 'package:foryou_music/widgets/menu_actions.dart';
import 'package:foryou_music/widgets/note_sheet.dart';
import 'package:foryou_music/widgets/rounded_ink.dart';
import 'package:hive_ce/hive.dart';
import 'package:provider/provider.dart';

import 'fakes/fake_engine.dart';
import 'fakes/temp_dir.dart';

typedef Window = ({Size size, EdgeInsets bars, double keyboard});

const upright = EdgeInsets.only(top: 22, bottom: 16);
const lying = EdgeInsets.only(top: 24, bottom: 16);

const Window phone = (size: Size(360, 803), bars: upright, keyboard: 0);
const Window sideways = (size: Size(803, 360), bars: lying, keyboard: 0);
const Window desktop = (
  size: Size(1280, 760),
  bars: EdgeInsets.zero,
  keyboard: 0,
);

const windows = <String, Window>{
  'phone': phone,
  'phone, typing': (size: Size(360, 803), bars: upright, keyboard: 290),
  'small phone, typing': (size: Size(320, 568), bars: upright, keyboard: 250),
  'sideways': sideways,
  'sideways, typing': (size: Size(803, 360), bars: lying, keyboard: 205),
  'small sideways, typing': (size: Size(568, 320), bars: lying, keyboard: 180),
  'desktop': desktop,
  'low desktop': (size: Size(900, 490), bars: EdgeInsets.zero, keyboard: 0),
  'Player window': (size: Size(360, 620), bars: EdgeInsets.zero, keyboard: 0),
  'small Player window': (
    size: Size(240, 200),
    bars: EdgeInsets.zero,
    keyboard: 0,
  ),
  'smallest Player window': (
    size: Size(150, 96),
    bars: EdgeInsets.zero,
    keyboard: 0,
  ),
};

const longName =
    'Songs for the long drive back to the village at the end of the year';

Song track(int n) => Song(
  id: 't$n',
  title: 'Song number $n',
  artist: 'Someone',
  album: 'Album',
  albumArtist: 'Someone',
  genre: 'Pop',
  year: 2020,
  trackNumber: n,
  durationMs: 200000,
  uri: 'file:///m/$n.mp3',
  sourceId: 's',
);

Future<Object?> askLanguage(BuildContext c) => askChoice<String>(
  c,
  title: c.l.languageTitle,
  current: 'en',
  choices: [
    (value: Language.system, label: c.l.languageSystem, detail: null),
    for (final lang in Language.all)
      (value: lang.code, label: lang.name, detail: null),
  ],
);

Future<Object?> askVolume(BuildContext c) => askChoice<int>(
  c,
  title: c.l.volumeNormalization,
  current: 1,
  choices: [
    (value: 0, label: c.l.coverAllSongs, detail: c.l.resetHistoryBody),
    (value: 1, label: c.l.coverMissingOnly, detail: c.l.removeFolderBody),
  ],
);

final popups = <String, Future<Object?> Function(BuildContext context)>{
  'note': (c) async => editNote(c, track(1)),
  'add to playlist': (c) async => showAddToPlaylist(c, ['t1']),
  'playlist name': askPlaylistName,
  'delete playlist': (c) =>
      confirmDeletePlaylist(c, Playlist(id: 'x', name: '$longName, ' * 3)),
  'album cover': askAlbumCoverMode,
  'queue': (c) async => showQueueSheet(c),
  'language': askLanguage,
  'volume': askVolume,
  'history': (c) => confirmAction(
    c,
    title: c.l.resetHistoryTitle,
    body: c.l.resetHistoryBody,
    action: c.l.reset,
  ),
};

double contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05;
  final y = b.computeLuminance() + 0.05;
  return math.max(x, y) / math.min(x, y);
}

void main() {
  late Directory dir;
  late CollectionsController collections;
  late PlayerController player;
  final sheet = GlobalKey();

  void look(WidgetTester tester, Window w, {bool typing = true}) {
    final up = typing ? w.keyboard : 0.0;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = w.size;
    tester.view.viewPadding = FakeViewPadding(
      top: w.bars.top,
      bottom: w.bars.bottom,
    );
    tester.view.padding = FakeViewPadding(
      top: w.bars.top,
      bottom: up > 0 ? 0 : w.bars.bottom,
    );
    tester.view.viewInsets = FakeViewPadding(bottom: up);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> start(WidgetTester tester) async {
    await tester.runAsync(() async {
      final inter = FontLoader('Inter');
      for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
        if (!f.path.contains('Inter_')) continue;
        inter.addFont(f.readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await inter.load();
      dir = tempDir('foryou_glass');
      Hive.init(dir.path);
      collections = await CollectionsController.open();
      await collections.createPlaylist('Night drive', songIds: ['t2']);
      await collections.createPlaylist(longName);
      await collections.setNote('t1', 'Rain at the bus stop. ' * 12);
    });
    player = PlayerController(FakeEngine(), recordPlay: (_) async {});
    await player.playQueue([for (var i = 1; i <= 12; i++) track(i)]);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
  }

  Future<BuildContext> page(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    Color color = Colors.white,
    Widget? child,
  }) async {
    await tester.pumpWidget(
      RepaintBoundary(
        key: sheet,
        child: MultiProvider(
          key: ValueKey(locale),
          providers: [
            ChangeNotifierProvider.value(value: collections),
            ChangeNotifierProvider.value(value: player),
            ChangeNotifierProvider(create: (_) => NoticeController()),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ColoredBox(
              color: color,
              child: child ?? const SizedBox.expand(key: ValueKey('page')),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    return tester.element(find.byType(ColoredBox).first);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    var closed = false;
    Hive.close().then((_) => closed = true);
    for (var i = 0; !closed; i++) {
      if (i > 500) fail('Hive did not close');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.runAsync(() async => dir.deleteSync(recursive: true));
  }

  Future<void> leave(WidgetTester tester) async {
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await settle(tester);
    expect(find.byType(GlassPopup), findsNothing);
  }

  Future<Color Function(Offset at)> photo(WidgetTester tester) async {
    late ui.Image image;
    late ByteData bytes;
    await tester.runAsync(() async {
      image =
          await (sheet.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage();
      bytes = (await image.toByteData())!;
    });
    return (at) {
      final i = (at.dy.floor() * image.width + at.dx.floor()) * 4;
      return Color.fromARGB(
        255,
        bytes.getUint8(i),
        bytes.getUint8(i + 1),
        bytes.getUint8(i + 2),
      );
    };
  }

  Future<void> reaches(WidgetTester tester, Element target, String why) async {
    await Scrollable.ensureVisible(target, alignment: 0.5);
    await tester.pump();
    expect(
      find.byElementPredicate((e) => e == target).hitTestable(),
      findsOneWidget,
      reason: why,
    );
  }

  Future<void> fits(WidgetTester tester, Window w, String why) async {
    expect(tester.takeException(), isNull, reason: why);
    final panel = tester.getRect(find.byType(GlassPanel));
    final floor = w.size.height - w.keyboard;
    expect(panel.height, greaterThan(40), reason: why);
    if (w.size.width < 500) {
      expect(panel.width / w.size.width, greaterThan(0.83), reason: why);
    }
    expect(panel.left, greaterThanOrEqualTo(0), reason: why);
    expect(panel.right, lessThanOrEqualTo(w.size.width), reason: why);
    expect(panel.top, greaterThanOrEqualTo(w.bars.top - 0.1), reason: why);
    expect(panel.bottom, lessThanOrEqualTo(floor), reason: why);
    for (final type in [FilledButton, TextButton, DialogChoice, TextField]) {
      for (final e in find.byType(type).evaluate().toList()) {
        await reaches(tester, e, '$why: $type');
      }
    }
    expect(tester.takeException(), isNull, reason: why);
  }

  testWidgets('every popup is one dark glass over one veil', (tester) async {
    await start(tester);
    for (final w in [phone, sideways, desktop]) {
      look(tester, w);
      final context = await page(tester);
      for (final MapEntry(key: name, value: open) in popups.entries) {
        final why = '$name at ${w.size}';
        unawaited(open(context));
        await settle(tester);
        expect(find.byType(GlassPopup), findsOneWidget, reason: why);
        expect(find.byType(GlassPanel), findsOneWidget, reason: why);
        final veils = tester.widgetList<ModalBarrier>(
          find.byType(ModalBarrier),
        );
        expect(veils.last.color, AppGlass.veil, reason: why);
        await leave(tester);
      }
    }
    await close(tester);
  });

  test('no popup is built any other way', () {
    final other = RegExp(
      r'\b(AlertDialog|SimpleDialog|Dialog|AboutDialog|showDialog|'
      r'showGeneralDialog|showModalBottomSheet|showBottomSheet|'
      r'showAboutDialog|showCupertinoDialog)\b *[<(.]',
    );
    final found = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          for (final m in other.allMatches(f.readAsStringSync()))
            '${f.path.replaceAll(r'\', '/')} ${m[1]}',
    ];
    expect(found.toSet(), {
      'lib/widgets/glass_popup.dart showDialog',
      'lib/widgets/glass_popup.dart Dialog',
      'lib/widgets/glass_popup.dart showModalBottomSheet',
      'lib/widgets/context_menu.dart showGeneralDialog',
    });
  });

  testWidgets('words stay readable over a white page', (tester) async {
    await start(tester);
    for (final w in [phone, sideways, desktop]) {
      look(tester, w);
      final context = await page(tester);
      for (final MapEntry(key: name, value: open) in popups.entries) {
        unawaited(open(context));
        await settle(tester);
        final at = await photo(tester);
        final panel = tester.getRect(find.byType(GlassPanel));
        var behind = Colors.black;
        for (var y = panel.top + 34; y < panel.bottom - 34; y += 3) {
          for (final x in [panel.left + 8, panel.right - 9]) {
            final c = at(Offset(x, y));
            if (c.computeLuminance() > behind.computeLuminance()) behind = c;
          }
        }
        expect(behind, isNot(Colors.black));
        final words = find.descendant(
          of: find.byType(GlassPanel),
          matching: find.byType(RichText),
        );
        for (final e in words.evaluate()) {
          if (e.findAncestorWidgetOfExactType<FilledButton>() != null) continue;
          final faint =
              e.findAncestorWidgetOfExactType<InputDecorator>() != null ||
              e.findAncestorWidgetOfExactType<Icon>() != null;
          final span = (e.widget as RichText).text;
          final color = Color.alphaBlend(span.style!.color!, behind);
          expect(
            contrast(color, behind),
            greaterThanOrEqualTo(faint ? 3 : 4.5),
            reason: '$name at ${w.size}: "${span.toPlainText()}" on $behind',
          );
        }
        await leave(tester);
      }
    }
    await close(tester);
  });

  testWidgets('popups fit every window and text size', (tester) async {
    await start(tester);
    final names = popups.keys.toList();
    var turn = 0;
    for (final scale in [0.9, 1.3, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      for (final MapEntry(key: place, value: w) in windows.entries) {
        look(tester, w, typing: false);
        final context = await page(tester, locale: const Locale('ru'));
        for (final name in names) {
          turn++;
          unawaited(popups[name]!(context));
          await settle(tester);
          look(tester, w);
          await settle(tester);
          await fits(tester, w, '$name, $place, text x$scale');
          await leave(tester);
          look(tester, w, typing: false);
        }
      }
    }
    expect(turn, names.length * windows.length * 3);
    await close(tester);
  });

  testWidgets('popups fit in every language', (tester) async {
    await start(tester);
    for (final locale in AppLocalizations.supportedLocales) {
      for (final w in [phone, sideways]) {
        look(tester, w);
        final context = await page(tester, locale: locale);
        for (final MapEntry(key: name, value: open) in popups.entries) {
          final why = '$name in $locale at ${w.size}';
          unawaited(open(context));
          await settle(tester);
          await fits(tester, w, why);
          if (name != 'delete playlist') {
            final title = tester.widget<GlassPopup>(find.byType(GlassPopup));
            final words = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.text(title.title).first,
                matching: find.byType(RichText),
              ),
            );
            expect(words.didExceedMaxLines, isFalse, reason: why);
          }
          await leave(tester);
        }
      }
    }
    await close(tester);
  });

  testWidgets('a long list runs to the edge and ends above the corner', (
    tester,
  ) async {
    await start(tester);
    look(tester, sideways);
    final context = await page(tester);
    unawaited(askLanguage(context));
    await settle(tester);
    final panel = tester.getRect(find.byType(GlassPanel));
    final list = find.descendant(
      of: find.byType(GlassPopup),
      matching: find.byType(SingleChildScrollView),
    );
    expect(tester.getRect(list).bottom, closeTo(panel.bottom, 0.5));
    final title = tester.getTopLeft(find.text('Language')).dx;
    expect(tester.getTopLeft(find.byType(Icon).first).dx, closeTo(title, 0.5));
    await tester.drag(list, const Offset(0, -600));
    await settle(tester);
    expect(
      tester.getRect(find.byType(DialogChoice).last).bottom,
      closeTo(panel.bottom - GlassPopup.listEnd, 0.5),
    );
    await close(tester);
  });

  testWidgets('a long sheet leaves room to tap outside', (tester) async {
    await start(tester);
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await collections.createPlaylist('Playlist $i');
      }
    });
    look(tester, phone);
    final context = await page(tester);
    unawaited(showAddToPlaylist(context, ['t1']));
    await settle(tester);
    final panel = tester.getRect(find.byType(GlassPanel));
    expect(panel.top, greaterThan(803 * 0.15));
    expect(panel.bottom, closeTo(803 - 16 - 12, 0.5));
    await reaches(
      tester,
      find.byType(ListTile).evaluate().last,
      'the last playlist',
    );
    await tester.tapAt(const Offset(180, 60));
    await settle(tester);
    expect(find.byType(GlassPopup), findsNothing);
    await close(tester);
  });

  testWidgets('answers come back, a tap outside means no', (tester) async {
    await start(tester);
    look(tester, phone);
    final context = await page(tester);
    final semantics = tester.ensureSemantics();

    Object? picked = 'nothing yet';
    unawaited(askLanguage(context).then((v) => picked = v));
    await settle(tester);
    FontWeight? weight(String label) =>
        tester.widget<Text>(find.text(label)).style?.fontWeight;
    expect(weight('English'), FontWeight.w700);
    expect(weight('Русский'), FontWeight.w500);
    expect(
      tester.getSemantics(find.text('English')),
      isSemantics(
        label: 'English',
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Русский')),
      isSemantics(
        label: 'Русский',
        hasCheckedState: true,
        isChecked: false,
        isInMutuallyExclusiveGroup: true,
      ),
    );
    await tester.tap(find.text('Русский'));
    await settle(tester);
    expect(picked, 'ru');
    unawaited(askLanguage(context).then((v) => picked = v));
    await settle(tester);
    await tester.tapAt(const Offset(180, 60));
    await settle(tester);
    expect(picked, isNull);

    unawaited(askAlbumCoverMode(context).then((v) => picked = v));
    await settle(tester);
    expect(find.byIcon(Icons.radio_button_off_rounded), findsNothing);
    expect(
      tester.getTopLeft(find.byType(DialogChoice).first).dx + 24,
      closeTo(tester.getTopLeft(find.text(context.l.useCoverFor)).dx, 0.5),
    );
    await leave(tester);

    bool? sure;
    Future<void> ask(Future<void> Function() answer) async {
      sure = null;
      unawaited(
        confirmAction(
          context,
          title: 'Sure?',
          body: 'It stays.',
          action: 'Do it',
        ).then((v) => sure = v),
      );
      await settle(tester);
      await answer();
      await settle(tester);
    }

    await ask(() => tester.tap(find.text('Do it')));
    expect(sure, isTrue);
    await ask(() => tester.tap(find.text('Cancel')));
    expect(sure, isFalse);
    await ask(() => tester.tapAt(const Offset(180, 60)));
    expect(sure, isFalse);
    semantics.dispose();
    await close(tester);
  });

  testWidgets('the queue lines up and lifts the dragged song', (tester) async {
    await start(tester);
    look(tester, phone);
    final context = await page(tester);
    unawaited(showQueueSheet(context));
    await settle(tester);
    final panel = tester.getRect(find.byType(GlassPanel));
    expect(
      tester.getTopLeft(find.byType(CoverArt).first).dx,
      closeTo(tester.getTopLeft(find.text('Up next')).dx, 0.5),
    );
    final lifted = find.byWidgetPredicate(
      (w) =>
          w is DecoratedBox &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).boxShadow != null,
    );
    expect(lifted, findsNothing);
    final before = player.queue.map((s) => s.id).toList();
    final drag = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.drag_handle_rounded).at(2)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await drag.moveBy(const Offset(0, 40));
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveBy(const Offset(0, 50));
    await settle(tester);
    final card = tester.getRect(lifted);
    expect(card.left, greaterThan(panel.left));
    expect(card.right, lessThan(panel.right));
    await drag.up();
    await settle(tester);
    expect(lifted, findsNothing);
    expect(player.queue.map((s) => s.id), isNot(before));
    await close(tester);
  });

  testWidgets('dock, player pill and menu darken what is behind', (
    tester,
  ) async {
    await start(tester);
    look(tester, phone);
    await page(
      tester,
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          GlassPill(
            key: ValueKey('dock'),
            height: 64,
            child: SizedBox.expand(),
          ),
          GlassPill(
            key: ValueKey('pill'),
            height: 64,
            shade: AppGlass.pillShade,
            child: SizedBox.expand(),
          ),
        ],
      ),
    );
    final at = await photo(tester);
    double grey(String key) =>
        at(tester.getCenter(find.byKey(ValueKey(key)))).r * 255;
    expect(grey('dock'), inInclusiveRange(150, 172));
    expect(grey('pill'), inInclusiveRange(125, 147));

    final context = await page(tester);
    unawaited(
      showContextMenu(context, const Offset(60, 300), [
        for (final label in ['Play next', 'Add to queue', 'Favourite'])
          MenuAction(label, Icons.add_rounded, () {}),
      ]),
    );
    await settle(tester);
    final menu = await photo(tester);
    final label = tester.getRect(find.text('Add to queue'));
    final behind = menu(Offset(label.left - 6, label.center.dy));
    expect(behind.r * 255, inInclusiveRange(90, 125));
    expect(contrast(Colors.white, behind), greaterThanOrEqualTo(4.5));
    await close(tester);
  });
}
