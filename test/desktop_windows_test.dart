import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/desktop_windows/player_window.dart';
import 'package:foryou_music/desktop_windows/window_frame.dart';
import 'package:foryou_music/desktop_windows/window_hub.dart';
import 'package:foryou_music/desktop_windows/window_prefs.dart';
import 'package:foryou_music/l10n/gen/app_localizations.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('zz/windows');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late Set<int> views;

  WindowHub hubWith(
    MemoryWindowPrefs prefs, {
    String layout = ':close',
    bool x11 = true,
    bool wayland = false,
    bool ignored = false,
  }) {
    calls = [];
    views = {0};
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'setup':
          return {
            'composited': true,
            'x11': x11,
            'waylandSession': wayland,
            'onTopIgnored': ignored,
            'layout': layout,
            'mainView': 0,
          };
        case 'openPlayer':
          views.add(1);
          return 1;
        case 'closePlayer':
          views.remove(1);
      }
      return null;
    });
    return WindowHub(
      prefs: prefs,
      channel: channel,
      readyTimeout: const Duration(milliseconds: 200),
      findView: (id) => views.contains(id)
          ? TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView
          : null,
    );
  }

  Future<void> fromNative(String method, [Object? args]) =>
      messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('button layout', () {
    test('follows the system order and side', () {
      final l = ButtonLayout.parse('close,minimize,maximize:menu');
      expect(l.left, [
        WindowButton.close,
        WindowButton.minimize,
        WindowButton.maximize,
      ]);
      expect(l.right, isEmpty);
      expect(l.closeOnLeft, isTrue);
    });

    test('keeps only known buttons', () {
      final l = ButtonLayout.parse('appmenu:close');
      expect(l.left, isEmpty);
      expect(l.right, [WindowButton.close]);
    });

    test('falls back when the setting is empty or broken', () {
      expect(ButtonLayout.parse(''), same(ButtonLayout.fallback));
      expect(ButtonLayout.parse('menu:'), same(ButtonLayout.fallback));
      expect(ButtonLayout.parse('nonsense'), same(ButtonLayout.fallback));
    });
  });

  group('window hub', () {
    test('setup sends the frame choice and reads the desktop', () async {
      final hub = hubWith(MemoryWindowPrefs(systemFrame: true));
      await hub.setup();
      expect(calls.single.arguments, {'customFrame': false, 'onTop': false});
      expect(hub.customFrame, isFalse);
      expect(hub.composited, isTrue);
      expect(hub.layout.right, [WindowButton.close]);
    });

    testWidgets(
      'detach opens the window with the saved size and dock closes it',
      (tester) async {
        final prefs = MemoryWindowPrefs(
          playerWindowSize: const Size(420, 150),
          playerWindowPosition: const Offset(30, 40),
          playerOnTop: true,
        );
        final hub = hubWith(prefs);
        await tester.runAsync(hub.setup);
        await tester.runAsync(hub.detach);
        final open = calls.firstWhere((c) => c.method == 'openPlayer');
        expect(open.arguments, {
          'width': 420,
          'height': 150,
          'x': 30,
          'y': 40,
          'onTop': true,
        });
        expect(hub.detached, isTrue);
        expect(hub.playerView, 1);
        expect(prefs.playerDetached, isTrue);

        await tester.runAsync(() async {
          final done = hub.dock();
          await Future<void>.delayed(Duration.zero);
          tester.binding.scheduleFrame();
          await tester.pump();
          await done;
        });
        expect(hub.detached, isFalse);
        expect(hub.playerView, isNull);
        expect(calls.last.method, 'closePlayer');
        expect(prefs.playerDetached, isFalse);
      },
    );

    testWidgets('a view that never shows up closes the window again', (
      tester,
    ) async {
      final hub = hubWith(MemoryWindowPrefs());
      await tester.runAsync(hub.setup);
      views = {0};
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'openPlayer' ? 7 : null;
      });
      await tester.runAsync(hub.detach);
      expect(hub.detached, isFalse);
      expect(calls.last.method, 'closePlayer');
    });

    test('native state and close requests reach the hub', () async {
      final prefs = MemoryWindowPrefs();
      final hub = hubWith(prefs);
      await fromNative('state', {
        'view': 0,
        'maximized': true,
        'fullscreen': false,
        'tiled': false,
        'focused': false,
      });
      expect(hub.stateOf(0).maximized, isTrue);
      expect(hub.stateOf(0).square, isTrue);
      expect(hub.stateOf(0).focused, isFalse);
      expect(hub.stateOf(5).square, isFalse);
    });

    test('on top is saved and sent', () async {
      final prefs = MemoryWindowPrefs();
      final hub = hubWith(prefs);
      await hub.setOnTop(true);
      expect(prefs.playerOnTop, isTrue);
      expect(calls.last.method, 'setOnTop');
      expect(calls.last.arguments, {'on': true});
    });

    test(
      'on top on Wayland asks to reopen the app until it runs on X11',
      () async {
        final wayland = hubWith(
          MemoryWindowPrefs(playerOnTop: true),
          x11: false,
          wayland: true,
        );
        await wayland.setup();
        expect(wayland.onTopNeedsRestart, isTrue);
        final xwayland = hubWith(
          MemoryWindowPrefs(playerOnTop: true),
          wayland: true,
        );
        await xwayland.setup();
        expect(xwayland.onTopNeedsRestart, isFalse);
        final cosmic = hubWith(
          MemoryWindowPrefs(playerOnTop: true),
          x11: false,
          wayland: true,
          ignored: true,
        );
        await cosmic.setup();
        expect(cosmic.onTopIgnored, isTrue);
        expect(cosmic.onTopNeedsRestart, isFalse);
        final off = hubWith(MemoryWindowPrefs(), x11: false, wayland: true);
        await off.setup();
        expect(off.onTopNeedsRestart, isFalse);
      },
    );

    test('a changed frame choice waits for the app to reopen', () async {
      final prefs = MemoryWindowPrefs();
      final hub = hubWith(prefs);
      await hub.setup();
      expect(hub.frameNeedsRestart, isFalse);
      prefs.systemFrame = true;
      expect(hub.frameNeedsRestart, isTrue);
    });
  });

  group('player models', () {
    test('the window size picks the model', () {
      expect(PlayerWindow.modelFor(const Size(360, 620)), PlayerModel.panel);
      expect(PlayerWindow.modelFor(const Size(200, 200)), PlayerModel.small);
      expect(PlayerWindow.modelFor(const Size(440, 150)), PlayerModel.long);
      expect(PlayerWindow.modelFor(const Size(900, 400)), PlayerModel.long);
      expect(PlayerWindow.modelFor(const Size(500, 500)), PlayerModel.panel);
      expect(PlayerWindow.modelFor(const Size(320, 220)), PlayerModel.long);
      expect(PlayerWindow.modelFor(const Size(250, 500)), PlayerModel.small);
      expect(PlayerWindow.modelFor(const Size(500, 340)), PlayerModel.small);
    });

    test('layouts follow the size inside each model', () {
      expect(PanelModel.wide(const Size(360, 620)), isFalse);
      expect(PanelModel.wide(const Size(760, 520)), isTrue);
      expect(PanelModel.scaleFor(const Size(360, 620)), 1);
      expect(PanelModel.scaleFor(const Size(560, 820)), closeTo(1.46, 0.01));
      expect(SmallModel.stacked(const Size(240, 470)), isTrue);
      expect(SmallModel.stacked(const Size(220, 220)), isFalse);
      expect(SmallModel.lyricsBelow(const Size(240, 470)), isFalse);
      expect(SmallModel.lyricsBelow(const Size(200, 1000)), isTrue);
      expect(LongModel.scaleFor(150), 1);
      expect(LongModel.scaleFor(330), 1.5);
      for (final size in const [
        Size(1920, 1048),
        Size(1600, 900),
        Size(1366, 736),
        Size(1700, 420),
      ]) {
        final cover = WideLayout.coverFor(size);
        final left = WideLayout.coverLeft(size);
        final (words, width) = WideLayout.lyricsSpan(size);
        expect(size.width - words - width, closeTo(left, 0.5), reason: '$size');
        expect(left, greaterThan(size.width * 0.1), reason: '$size');
        expect(
          words - left - cover,
          closeTo(cover * 0.27, 0.5),
          reason: '$size',
        );
      }
      expect(
        WideLayout.lyricsScale(const Size(1920, 1048)) * 26,
        closeTo(44.6, 0.5),
      );
    });

    test('a smaller Player window keeps the layout it always had', () {
      for (final size in const [Size(900, 560), Size(760, 520)]) {
        final pad = WideLayout.padFor(size);
        final cover = WideLayout.coverFor(size);
        expect(cover, closeTo(size.width * 0.36, 0.01));
        expect(WideLayout.coverLeft(size), pad);
        final (words, width) = WideLayout.lyricsSpan(size);
        expect(words, closeTo(pad + cover + pad * 1.5, 0.01));
        expect(words + width, closeTo(size.width - pad, 0.01));
        expect(WideLayout.lyricsScale(size), closeTo(size.width / 900, 0.01));
      }
    });
  });

  group('window frame', () {
    Widget framed(WindowHub? hub, {bool titleBar = true}) => MultiProvider(
      providers: [if (hub != null) ChangeNotifierProvider.value(value: hub)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) =>
            WindowFrame(view: 0, titleBar: titleBar, child: child!),
        home: const Scaffold(body: Text('body')),
      ),
    );

    testWidgets('no hub means no frame', (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [Provider.value(value: 0)],
          child: MaterialApp(
            builder: (context, child) => Builder(
              builder: (context) => WindowFrame(view: 0, child: child!),
            ),
            home: const Text('body'),
          ),
        ),
      );
      expect(find.byType(WindowTitleBar), findsNothing);
      expect(find.byType(ResizeEdges), findsNothing);
    });

    testWidgets('custom frame draws buttons, edges and moves content down', (
      tester,
    ) async {
      final hub = hubWith(
        MemoryWindowPrefs(),
        layout: 'close,minimize,maximize:',
      );
      await tester.runAsync(hub.setup);
      await tester.pumpWidget(framed(hub));
      expect(find.byType(WindowCircle), findsNWidgets(3));
      expect(find.byType(ResizeEdges), findsOneWidget);
      expect(find.byType(ClipRRect), findsWidgets);
      final top = tester.getTopLeft(find.byType(WindowCircle).first);
      expect(top.dx, lessThan(40));
      final ctx = tester.element(find.text('body'));
      expect(MediaQuery.paddingOf(ctx).top, WindowFrame.barHeight);

      await tester.tap(find.bySemanticsLabel('Minimize'));
      expect(calls.last.method, 'minimize');
      await tester.tap(find.bySemanticsLabel('Maximize'));
      expect(calls.last.method, 'toggleMaximize');
      await tester.tap(find.bySemanticsLabel('Close'));
      expect(calls.last.method, 'close');
    });

    testWidgets('a maximized window drops corners and resize edges', (
      tester,
    ) async {
      final hub = hubWith(MemoryWindowPrefs());
      await tester.runAsync(hub.setup);
      await fromNative('state', {'view': 0, 'maximized': true});
      await tester.pumpWidget(framed(hub));
      expect(find.byType(ResizeEdges), findsNothing);
      expect(WindowFrame.radiusOf(hub, 0), 0);
      expect(find.bySemanticsLabel('Restore'), findsNothing);
    });

    testWidgets('system frame keeps the app untouched', (tester) async {
      final hub = hubWith(MemoryWindowPrefs(systemFrame: true));
      await tester.runAsync(hub.setup);
      await tester.pumpWidget(framed(hub));
      expect(find.byType(WindowTitleBar), findsNothing);
      expect(find.byType(ResizeEdges), findsNothing);
    });

    testWidgets('dragging the title bar asks the desktop to move', (
      tester,
    ) async {
      final hub = hubWith(MemoryWindowPrefs());
      await tester.runAsync(hub.setup);
      await tester.pumpWidget(framed(hub));
      await tester.drag(find.byType(WindowDragArea), const Offset(60, 0));
      await tester.pump(const Duration(milliseconds: 500));
      expect(calls.map((c) => c.method), contains('startMove'));
    });
  });
}
