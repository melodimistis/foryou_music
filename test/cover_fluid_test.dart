import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/cover_colors/cover_fluid.dart';
import 'package:foryou_music/cover_colors/cover_gradient.dart';
import 'package:foryou_music/cover_colors/cover_palette.dart';
import 'package:foryou_music/cover_colors/fluid_clock.dart';
import 'package:foryou_music/cover_colors/fluid_tones.dart';

CoverPalette paletteOf(List<int> colors) =>
    CoverPalette([for (final c in colors) CoverPalette.tame(Color(c))]);

final red = paletteOf([0xFFE02020, 0xFF802018, 0xFF301010]);
final blue = paletteOf([0xFF2030E0, 0xFF182080, 0xFF101030]);
final cream = paletteOf([0xFFE0D2BE, 0xFF5A5048, 0xFF101418]);

FluidPainter painterOf(WidgetTester tester) =>
    tester
            .widgetList<CustomPaint>(
              find.descendant(
                of: find.byType(CoverFluid),
                matching: find.byType(CustomPaint),
              ),
            )
            .map((w) => w.painter)
            .firstWhere((p) => p is FluidPainter)
        as FluidPainter;

Future<void> run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

double channel(double c) =>
    c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4).toDouble();

double luminance(double r, double g, double b) =>
    0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b);

Future<List<int>> pixelsOf(
  ui.FragmentShader shader,
  FluidTones tones,
  double seconds,
  Size size,
  Rect? quiet,
) async {
  final recorder = ui.PictureRecorder();
  FluidPainter(
    shader: shader,
    clock: FluidClock(seconds: seconds),
    look: FluidLook(tones),
    quiet: () => quiet,
    pixels: 1,
  ).paint(Canvas(recorder), size);
  final image = await recorder.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  final data = await image.toByteData();
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  group('fluid colors', () {
    test('a gray cover stays gray', () {
      final t = FluidTones.of(CoverPalette.fallback);
      for (final c in [t.ink, t.rim, t.glow]) {
        expect((c.r - c.g).abs(), lessThan(0.01));
        expect((c.g - c.b).abs(), lessThan(0.01));
      }
    });

    test('the dark part is almost black and the light part is light', () {
      for (final p in [CoverPalette.fallback, red, blue, cream]) {
        final t = FluidTones.of(p);
        expect(t.ink.computeLuminance(), lessThan(0.006));
        expect(t.rim.computeLuminance(), closeTo(FluidTones.rimLight, 0.01));
        expect(
          t.glow.computeLuminance(),
          inInclusiveRange(
            FluidTones.vividLight - 0.01,
            FluidTones.glowLight + 0.01,
          ),
        );
      }
      expect(
        FluidTones.of(cream).glow.computeLuminance(),
        greaterThan(FluidTones.of(red).glow.computeLuminance()),
      );
    });

    test('red stays red and blue stays blue instead of turning pastel', () {
      final r = HSLColor.fromColor(FluidTones.of(red).glow);
      expect(r.hue, anyOf(lessThan(15), greaterThan(345)));
      expect(r.lightness, lessThan(0.68));
      expect(r.saturation, greaterThan(0.5));
      final b = HSLColor.fromColor(FluidTones.of(blue).glow);
      expect(b.hue, inInclusiveRange(225, 245));
      expect(b.lightness, lessThan(0.68));
    });

    test('a white cover with a hint of red is not read as red', () {
      const paper = Color(0xFFFFFDFD);
      expect(HSLColor.fromColor(paper).saturation, greaterThan(0.9));
      final tamed = HSLColor.fromColor(CoverPalette.tame(paper));
      expect(tamed.saturation, lessThan(0.2));
      final beige = HSLColor.fromColor(
        CoverPalette.tame(const Color(0xFFE0D2BE)),
      );
      expect(beige.saturation, greaterThan(0.25));
    });
  });

  test('every wave keeps its own pace and never jumps', () {
    final paces = <double>{};
    for (var i = 0; i < 12; i++) {
      final a = FluidClock.phaseOf(i, 0), b = FluidClock.phaseOf(i, 1);
      paces.add(double.parse(sin(b - a).toStringAsFixed(4)));
      for (final t in [0.0, 59.0, 3601.0, 86400.0]) {
        final now = FluidClock.phaseOf(i, t);
        final next = FluidClock.phaseOf(i, t + 0.033);
        expect(now, inInclusiveRange(0, 2 * pi));
        expect(sin(next - now).abs(), lessThan(0.01));
      }
    }
    expect(paces, hasLength(12));
  });

  test('the grain is always a whole number of screen pixels', () {
    for (final p in [1.0, 1.25, 1.5, 2.0, 2.625, 3.0, 3.5]) {
      final dots = p / FluidPainter.grainOf(p);
      expect(dots, closeTo(dots.roundToDouble(), 1e-9));
      expect(dots, greaterThanOrEqualTo(1));
    }
  });

  testWidgets('small text over the liquid stays readable for any cover', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final program = await ui.FragmentProgram.fromAsset(CoverFluid.asset);
      final shader = program.fragmentShader();
      const size = Size(345, 170);
      const text = Rect.fromLTRB(18, 44, 223, 128);
      final covers = {
        'gray': CoverPalette.fallback,
        'white': paletteOf([0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF]),
        'yellow': paletteOf([0xFFFFEE00, 0xFFFFFF66, 0xFFFFCC00]),
        'red': red,
      };
      for (final cover in covers.entries) {
        final tones = FluidTones.of(cover.value);
        var worst = double.infinity;
        var brightest = 0.0;
        for (var k = 0; k < 6; k++) {
          final rgba = await pixelsOf(
            shader,
            tones,
            31.0 + k * 617,
            size,
            text,
          );
          for (var i = 0; i + 3 < rgba.length; i += 12) {
            final x = (i ~/ 4) % 345, y = (i ~/ 4) ~/ 345;
            final r = rgba[i] / 255, g = rgba[i + 1] / 255;
            final b = rgba[i + 2] / 255;
            final back = luminance(r, g, b);
            brightest = max(brightest, back);
            if (!text.contains(Offset(x.toDouble(), y.toDouble()))) continue;
            double over(double c) => 0.7 + 0.3 * c;
            final front = luminance(over(r), over(g), over(b));
            worst = min(worst, (front + 0.05) / (back + 0.05));
          }
        }
        expect(worst, greaterThan(5), reason: cover.key);
        expect(brightest, greaterThan(0.12), reason: cover.key);
      }
    });
  });

  testWidgets('the liquid still shows behind words as wide as the card', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final program = await ui.FragmentProgram.fromAsset(CoverFluid.asset);
      final shader = program.fragmentShader();
      const size = Size(800, 220);
      const text = Rect.fromLTRB(24, 40, 776, 180);
      for (final palette in [CoverPalette.fallback, red, blue, cream]) {
        for (var k = 0; k < 6; k++) {
          final rgba = await pixelsOf(
            shader,
            FluidTones.of(palette),
            31.0 + k * 617,
            size,
            text,
          );
          var lit = 0, all = 0;
          for (var i = 0; i + 3 < rgba.length; i += 28) {
            all++;
            if (max(rgba[i], max(rgba[i + 1], rgba[i + 2])) > 44) lit++;
          }
          expect(lit / all, greaterThan(0.25));
        }
      }
    });
  });

  group('the liquid', () {
    setUp(CoverFluid.forget);

    testWidgets('moves on screen, rests on another tab and comes back', (
      tester,
    ) async {
      await tester.runAsync(CoverFluid.prepare);
      Widget app(int tab) => MaterialApp(
        home: IndexedStack(
          index: tab,
          children: [
            CoverFluid(palette: red, start: 10),
            const Text('other'),
          ],
        ),
      );
      await tester.pumpWidget(app(0));
      final clock = painterOf(tester).clock;
      await run(tester, 1000);
      expect(clock.seconds, inInclusiveRange(10.8, 11.1));

      await tester.pumpWidget(app(1));
      await run(tester, 200);
      final left = clock.seconds;
      await run(tester, 1000);
      expect(clock.seconds, left);
      expect(clock.waiting, isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pumpWidget(app(0));
      await run(tester, 1000);
      expect(clock.seconds, inInclusiveRange(left + 0.8, left + 1.1));
    });

    testWidgets('draws about thirty times a second', (tester) async {
      await tester.runAsync(CoverFluid.prepare);
      await tester.pumpWidget(
        MaterialApp(home: CoverFluid(palette: red, start: 10)),
      );
      final clock = painterOf(tester).clock;
      var ticks = 0;
      clock.addListener(() => ticks++);
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(microseconds: 8333));
      }
      expect(ticks, inInclusiveRange(24, 32));
    });

    testWidgets('rests under another page and goes on after it closes', (
      tester,
    ) async {
      await tester.runAsync(CoverFluid.prepare);
      await tester.pumpWidget(
        MaterialApp(home: CoverFluid(palette: red, start: 10)),
      );
      final clock = painterOf(tester).clock;
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('x')),
        ),
      );
      await run(tester, 1500);
      final left = clock.seconds;
      await run(tester, 500);
      expect(clock.seconds, left);
      expect(clock.waiting, isFalse);

      navigator.pop();
      await run(tester, 1000);
      expect(clock.seconds, greaterThan(left + 0.5));
    });

    testWidgets('stands still but is still drawn without animations', (
      tester,
    ) async {
      await tester.runAsync(CoverFluid.prepare);
      final shot = GlobalKey();
      Widget app(CoverPalette palette) => MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Center(
          child: RepaintBoundary(
            key: shot,
            child: SizedBox(
              width: 300,
              height: 120,
              child: CoverFluid(palette: palette, start: 10),
            ),
          ),
        ),
      );
      await tester.pumpWidget(app(red));
      await run(tester, 500);
      final painter = painterOf(tester);
      expect(painter.clock.seconds, 10);
      expect(painter.clock.waiting, isFalse);
      expect(painter.look.tones, FluidTones.of(red));
      final shades = await tester.runAsync(() async {
        final box =
            shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await box.toImage();
        final rgba = (await image.toByteData())!.buffer.asUint8List();
        image.dispose();
        return {for (var i = 0; i < rgba.length; i += 4) rgba[i] ~/ 16};
      });
      expect(shades!.length, greaterThan(6));

      await tester.pumpWidget(app(blue));
      expect(painterOf(tester).look.tones, FluidTones.of(blue));
    });

    testWidgets('melts from one cover color into the next', (tester) async {
      await tester.runAsync(CoverFluid.prepare);
      Widget app(CoverPalette palette) =>
          MaterialApp(home: CoverFluid(palette: palette, start: 10));
      await tester.pumpWidget(app(red));
      expect(
        painterOf(tester).look.tones.glow.computeLuminance(),
        lessThan(0.01),
      );
      await run(tester, 2000);
      expect(painterOf(tester).look.tones, FluidTones.of(red));

      await tester.pumpWidget(app(blue));
      await run(tester, 600);
      final between = painterOf(tester).look.tones;
      expect(between, isNot(FluidTones.of(red)));
      expect(between, isNot(FluidTones.of(blue)));
      await run(tester, 1500);
      expect(painterOf(tester).look.tones, FluidTones.of(blue));
    });

    testWidgets('goes on where it was when the page is built again', (
      tester,
    ) async {
      await tester.runAsync(CoverFluid.prepare);
      await tester.pumpWidget(
        MaterialApp(home: CoverFluid(palette: red, start: 50)),
      );
      await run(tester, 1000);
      final left = painterOf(tester).clock.seconds;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(home: CoverFluid(palette: red)));
      expect(painterOf(tester).clock.seconds, left);
    });

    testWidgets('falls back to the old gradient if the shader cannot load', (
      tester,
    ) async {
      final log = debugPrint;
      debugPrint = (_, {wrapWidth}) {};
      await tester.runAsync(() => CoverFluid.prepare('shaders/missing.frag'));
      debugPrint = log;
      expect(CoverFluid.ready, isFalse);
      await tester.pumpWidget(
        MaterialApp(
          home: CoverFluid(palette: red, child: const Text('words')),
        ),
      );
      await run(tester, 1000);
      expect(find.byType(CoverGradient), findsOneWidget);
      expect(find.text('words'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
