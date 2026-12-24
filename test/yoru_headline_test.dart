import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/app/layout.dart';
import 'package:foryou_music/cover_colors/cover_fluid.dart';
import 'package:foryou_music/cover_colors/cover_gradient.dart';
import 'package:foryou_music/cover_colors/cover_palette.dart';
import 'package:foryou_music/l10n/gen/app_localizations.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/providers/yoru_controller.dart';
import 'package:foryou_music/providers/yoru_messages_controller.dart';
import 'package:foryou_music/services/yoru_messages/message_writer.dart';
import 'package:foryou_music/widgets/cover_art.dart';
import 'package:foryou_music/widgets/yoru_headline.dart';
import 'package:provider/provider.dart';

Uint8List image(List<(int, int, int, int)> blocks) {
  final out = <int>[];
  for (final (r, g, b, n) in blocks) {
    for (var i = 0; i < n; i++) {
      out.addAll([r, g, b, 255]);
    }
  }
  return Uint8List.fromList(out);
}

class FakeYoru extends ChangeNotifier implements YoruController {
  @override
  bool get enabled => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class FakeMessages implements YoruMessagesController {
  FakeMessages({
    this.body = '"paper boats along the gutter..." Play it with me?',
    this.song,
  });

  final String body;
  final Song? song;
  final opened = <String>[];

  @override
  Future<YoruMessage> headline() async => YoruMessage(
    id: 0,
    when: DateTime(2026),
    kind: MessageKind.lyric,
    body: body,
    payload: 'song:x',
  );

  @override
  Song? songOf(String payload) => song;

  @override
  Future<void> open(String payload) async => opened.add(payload);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

const covered = Song(
  id: 'x',
  title: 'Paper Boats',
  artist: 'Someone',
  uri: 'file:///x.mp3',
  sourceId: 's',
  coverKey: 'cover',
);

const screens = {
  'phone': Size(360, 803),
  'small phone': Size(320, 640),
  'sideways phone': Size(803, 360),
  'small sideways phone': Size(640, 360),
  'tablet': Size(700, 1000),
  'desktop': Size(1200, 800),
};

Future<void> showHero(
  WidgetTester tester,
  Size size,
  FakeMessages messages, {
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<YoruController>.value(value: FakeYoru()),
        Provider<YoruMessagesController>.value(value: messages),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Column(children: [YoruHeadline()])),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(YoruHeadline.change);
  await tester.pump(YoruHeadline.change);
}

Rect wordsIn(WidgetTester tester) => tester.getRect(
  find.ancestor(of: find.text('YORU'), matching: find.byType(Column)).first,
);

void main() {
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
      if (!f.path.contains('Inter_')) continue;
      inter.addFont(f.readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await inter.load();
  });

  tearDown(() {
    final binding = TestWidgetsFlutterBinding.instance;
    binding.platformDispatcher.views.first.reset();
    binding.platformDispatcher.clearAllTestValues();
  });

  group('cover palette', () {
    test('picks three distinct colors, strongest first, kept readable', () {
      final p = CoverPalette.fromRgba(
        image([(230, 40, 60, 300), (30, 80, 220, 200), (250, 250, 250, 50)]),
      );
      expect(p.colors.length, CoverPalette.count);
      final first = HSLColor.fromColor(p.colors[0]);
      expect(first.hue, anyOf(lessThan(20), greaterThan(330)));
      final second = HSLColor.fromColor(p.colors[1]);
      expect(second.hue, inInclusiveRange(200, 250));
      for (final c in p.colors) {
        final l = HSLColor.fromColor(c).lightness;
        expect(l, inInclusiveRange(0.17, 0.47));
      }
    });

    test('a gray cover stays gray, an empty one falls back', () {
      final gray = CoverPalette.fromRgba(image([(120, 120, 120, 100)]));
      for (final c in gray.colors) {
        expect((c.r - c.g).abs() < 0.01 && (c.g - c.b).abs() < 0.01, isTrue);
      }
      expect(CoverPalette.fromRgba(Uint8List(0)), same(CoverPalette.fallback));
    });

    test('blobs drift inside the card', () {
      for (var i = 0; i < 3; i++) {
        for (var t = 0.0; t < 1; t += 0.05) {
          final p = CoverGradientPainter.blobAt(i, t);
          expect(p.dx, inInclusiveRange(0, 1));
          expect(p.dy, inInclusiveRange(0, 1));
        }
      }
    });
  });

  test('a phone hero always keeps its cover, whatever the width', () {
    for (final width in [272.0, 312.0, 364.0, 500.0]) {
      for (final scale in [0.9, 1.0, 1.3, 2.0]) {
        final look = HeadlineLook.of(AppLayout.phone, width, scale);
        expect(look.corner, isTrue);
        expect(look.showsCover(width, scale), isTrue);
        expect(look.cover, inInclusiveRange(60, 76));
        expect(
          look.room(width, 20, cover: true).width,
          closeTo(width - 2 * look.pad, 0.01),
        );
      }
    }
  });

  test('elsewhere the cover sits beside the words and may give way', () {
    final desktop = HeadlineLook.of(AppLayout.desktop, 1100, 1);
    expect((desktop.height, desktop.cover, desktop.corner), (220, 172, false));
    expect(HeadlineLook.of(AppLayout.desktop, 380, 1).cover, lessThan(145));
    expect(
      HeadlineLook.of(AppLayout.desktop, 230, 1).showsCover(230, 1),
      isFalse,
    );
    final mini = HeadlineLook.of(AppLayout.mini, 671, 1);
    expect(mini.corner, isFalse);
    expect(mini.height, lessThan(360 * 0.4));
    expect(
      HeadlineLook.of(AppLayout.mini, 671, 2).height,
      greaterThan(mini.height),
    );
  });

  for (final MapEntry(key: name, value: size) in screens.entries) {
    testWidgets('$name hero: words and cover keep one even margin', (
      tester,
    ) async {
      await tester.runAsync(CoverFluid.prepare);
      for (final body in [
        '"paper boats along the gutter..." Play it with me?',
        '"But..." Play it with me?',
        'Morning! "Paper Boats" is ready, only you are missing :)',
      ]) {
        await showHero(tester, size, FakeMessages(body: body, song: covered));
        final card = tester.getRect(find.byType(CoverFluid));
        final cover = tester.getRect(find.byType(CoverArt));
        final words = wordsIn(tester);
        final look = HeadlineLook.of(AppLayout.of(size), card.width, 1);
        expect(card.height, look.height);
        expect(words.left - card.left, closeTo(look.pad, 0.5));
        expect(card.right - cover.right, closeTo(look.pad, 0.5));
        expect(words.overlaps(cover), isFalse);
        if (look.corner) {
          expect(cover.top - card.top, closeTo(look.pad, 0.5));
          expect(card.bottom - words.bottom, closeTo(look.pad, 0.5));
        } else {
          expect(cover.center.dy, closeTo(card.center.dy, 0.5));
          expect(words.center.dy, closeTo(card.center.dy, 0.5));
        }
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('no word of the hero is cut, up to larger text', (tester) async {
    await tester.runAsync(CoverFluid.prepare);
    for (final MapEntry(key: name, value: size) in screens.entries) {
      for (final scale in [0.9, 1.0, 1.15, 1.3]) {
        for (final body in [
          '"I try to explain away through planets, of course..." '
              'Still stuck in your head? Let\'s sing "Magnets" together.',
          '"I wish I could go back and tell you everything..." Duh, ngena '
              'banget. Puter "The Way I Loved You" bareng aku?',
          'Pagiii! Buka hari Selasa pake "Backburner" yuk, lagi jadi '
              'andalanmu kan akhir-akhir ini.',
        ]) {
          await showHero(
            tester,
            size,
            FakeMessages(body: body, song: covered),
            scale: scale,
          );
          expect(tester.takeException(), isNull, reason: '$name x$scale');
          final cut = find.descendant(
            of: find.byType(YoruHeadline),
            matching: find.byWidgetPredicate((w) => w is RichText),
          );
          for (final e in cut.evaluate()) {
            final p = e.renderObject! as RenderParagraph;
            expect(
              p.didExceedMaxLines,
              isFalse,
              reason: '$name x$scale: ${p.text.toPlainText()}',
            );
          }
        }
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('huge text still fits the hero, shortened if it must', (
    tester,
  ) async {
    await tester.runAsync(CoverFluid.prepare);
    for (final MapEntry(key: name, value: size) in screens.entries) {
      for (final body in [
        '"I wish I could go back and tell you everything I never..." Oof, '
            'that one hits. Play "The Way I Loved You" with me?',
        'Pagi! "Backburner" udah standby, tinggal kamunya :)',
      ]) {
        await showHero(
          tester,
          size,
          FakeMessages(body: body, song: covered),
          scale: 2,
        );
        expect(tester.takeException(), isNull, reason: name);
        final card = tester.getRect(find.byType(CoverFluid));
        final words = wordsIn(tester);
        expect(words.top, greaterThanOrEqualTo(card.top), reason: name);
        expect(words.bottom, lessThanOrEqualTo(card.bottom), reason: name);
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('wrapped lines are evened out without adding a line', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox));
    const text = 'Duh, ngena banget. Puter "Super Far" bareng aku?';
    final style = YoruHeadline.restStyle(13);
    final plain = YoruHeadline.measure(context, text, style, 276);
    final even = YoruHeadline.measure(context, text, style, 276, even: true);
    expect(plain.lines, 2);
    expect(even.lines, 2);
    expect(even.width, lessThan(plain.width - 40));
    expect(YoruHeadline.measure(context, text, style, even.width).lines, 2);
    expect(
      YoruHeadline.measure(context, text, style, 900, even: true).width,
      900,
    );
  });

  test('a quoted line is split from the invitation', () {
    final a = YoruHeadline.split(
      '"paper boats along the gutter..." Oof, that one hits. Play it with me?',
    );
    expect(a.quote, 'paper boats along the gutter...');
    expect(a.rest, 'Oof, that one hits. Play it with me?');
    final b = YoruHeadline.split('Morning! Ready for the day?');
    expect(b.quote, isNull);
    expect(b.rest, 'Morning! Ready for the day?');
  });

  testWidgets('the gradient paints and stops when animations are off', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: SizedBox(
          width: 400,
          height: 200,
          child: CoverGradient(palette: CoverPalette.fallback),
        ),
      ),
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(
      const SizedBox(
        width: 400,
        height: 200,
        child: CoverGradient(palette: CoverPalette.fallback),
      ),
    );
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final MapEntry(key: name, value: size) in screens.entries) {
    testWidgets('$name: the liquid keeps clear of the words, the card opens', (
      tester,
    ) async {
      await tester.runAsync(CoverFluid.prepare);
      final messages = FakeMessages();
      await showHero(tester, size, messages);
      for (var i = 0; i < 250; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final card = tester.getRect(find.byType(CoverFluid));
      final painter = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(CoverFluid),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((w) => w.painter)
          .whereType<FluidPainter>()
          .single;
      final words = wordsIn(tester).shift(-card.topLeft);
      final quiet = painter.look.quiet!;
      for (final (a, b) in [
        (quiet.left, words.left),
        (quiet.top, words.top),
        (quiet.right, words.right),
        (quiet.bottom, words.bottom),
      ]) {
        expect(a, closeTo(b, 0.5));
      }
      expect(words.width, lessThan(card.width - 30));

      await tester.tapAt(card.bottomRight - const Offset(16, 16));
      expect(messages.opened, ['song:x']);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
