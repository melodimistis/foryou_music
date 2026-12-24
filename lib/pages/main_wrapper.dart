import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:foryou_music/pages/search.dart';
import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:foryou_music/app/layout.dart';
import 'package:foryou_music/app/motion.dart';
import 'package:foryou_music/app/theme.dart';
import 'package:foryou_music/widgets/side_navbar.dart';
import 'package:foryou_music/pages/home.dart';
import 'package:foryou_music/pages/libraries.dart';
import 'package:foryou_music/widgets/top_navbar.dart';
import 'package:foryou_music/widgets/bottom_navbar.dart';
import 'package:foryou_music/pages/aboutus.dart';
import 'package:foryou_music/pages/legal_information.dart';
import 'package:foryou_music/pages/commitment.dart';
import 'package:foryou_music/pages/room.dart';
import 'package:foryou_music/providers/yoru_controller.dart';
import 'package:foryou_music/pages/music_player.dart';
import 'package:foryou_music/providers/player_controller.dart';
import 'package:foryou_music/providers/settings_controller.dart';
import 'package:foryou_music/providers/shell_controller.dart';
import 'package:foryou_music/widgets/desktop_shell.dart';
import 'package:foryou_music/widgets/mini_shell.dart';
import 'package:foryou_music/widgets/page_swap.dart';
import 'package:foryou_music/widgets/room_knocks.dart';
import 'package:foryou_music/widgets/search_view.dart';
import 'package:foryou_music/widgets/shell_pages.dart';
import '../l10n/l10n.dart';
import '../desktop_windows/window_hub.dart';

class MainWrapper extends StatefulWidget {
  const MainWrapper({super.key});

  @override
  State<MainWrapper> createState() => _MainWrapperState();
}

class _MainWrapperState extends State<MainWrapper>
    with TickerProviderStateMixin {
  String _title(int i) {
    final l = context.l;
    return [
      l.navHome,
      l.navSearch,
      l.navLibraries,
      l.navAboutUs,
      l.navLegal,
      l.navCommitment,
    ][i];
  }

  final _content = GlobalKey<NavigatorState>();
  final _pages = GlobalKey();
  final _search = GlobalKey();
  final _heroes = HeroController();
  late final _observer = _ContentObserver(() {
    if (mounted) setState(() {});
  });

  void _openPage(ShellPage page) {
    if (page == ShellPage.room) return _openRoom();
    (_content.currentState ?? Navigator.of(context)).push(page.route());
  }

  void _openRoom() {
    final content = _content.currentState;
    final navigator = content ?? Navigator.of(context);
    final hub = _hub;
    context.read<ShellController>().closePanels();
    if (hub != null && hub.detached) unawaited(hub.focusMain());
    if (content != null && _open && _maxed) _collapsePanel();
    final shown = RoomPage.shown;
    if (shown != null && shown.isActive && shown.navigator == navigator) {
      navigator.popUntil((route) => route == shown);
    } else {
      unawaited(navigator.push(ShellPage.room.route()));
    }
  }

  void _showPlayer() {
    if (!_open && !(_hub?.detached ?? false)) _openPanel(PanelView.cover);
  }

  void _openSettings() => _openPage(ShellPage.settings);

  void _openYoru() => _openPage(ShellPage.yoru);

  void _selectWide(int index) {
    _content.currentState?.popUntil((r) => r.isFirst);
    context.read<ShellController>().select(index);
  }

  bool get _contentCanPop => _content.currentState?.canPop() ?? false;

  Widget _buildPages(AppLayout layout) {
    final shell = context.read<ShellController>();
    final index = switch (layout) {
      AppLayout.phone when shell.index == ShellController.search =>
        ShellController.home,
      AppLayout.mini when shell.searching => ShellController.search,
      _ => shell.index,
    };
    final pages = [
      const HomePage(),
      switch (layout) {
        AppLayout.phone => const SizedBox.shrink(),
        AppLayout.mini => SearchPage(view: _search),
        AppLayout.desktop => const SearchPage(),
      },
      LibrariesPage(view: shell.libraryView),
      const AboutUsPage(),
      const LegalPage(),
      CommitmentPage(onReadLegal: () => _selectWide(ShellController.legal)),
    ];
    return PageSwap<int>(
      key: layout == AppLayout.desktop ? null : _pages,
      value: index,
      shift: (from, to) {
        final way = tabShift * (to - from).sign;
        return layout == AppLayout.phone ? Offset(way, 0) : Offset(0, way);
      },
      builder: (context, shown, seen) => FadeTransition(
        opacity: seen,
        child: IndexedStack(index: shown, children: pages),
      ),
    );
  }

  @override
  void dispose() {
    if (_shell?.onRoom == _openRoom) {
      _shell
        ?..onRoom = null
        ..onPlayer = null;
    }
    _hub?.removeListener(_onHub);
    _morph.dispose();
    _grow.dispose();
    _heroes.dispose();
    super.dispose();
  }

  WindowHub? _hub;
  ShellController? _shell;
  bool _wasDetached = false;

  void _onHub() {
    final now = _hub?.detached ?? false;
    final was = _wasDetached;
    _wasDetached = now;
    if (!mounted || now == was) return;
    if (now) {
      setState(() {
        _open = false;
        _panelQueue = false;
      });
      _morph.value = 0;
      _savePanel();
    } else {
      _openPanel(PanelView.cover);
    }
  }

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsController?>();
    _open = settings?.playerPanel ?? false;
    _maxed = settings?.playerPanelMax ?? false;
    _width = settings?.playerPanelWidth ?? panelWidth;
    _shell = context.read<ShellController>()
      ..onRoom = _openRoom
      ..onPlayer = _showPlayer;
    _hub = context.read<WindowHub?>();
    _wasDetached = _hub?.detached ?? false;
    _hub?.addListener(_onHub);
    if (_wasDetached) _open = false;
    _morph = AnimationController(
      vsync: this,
      duration: openDuration,
      value: _open ? 1 : 0,
    );
    _grow = AnimationController(vsync: this, value: 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!context.read<YoruController>().introSeen) {
        _openYoru();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final shell = context.watch<ShellController>();
    return PopScope(
      canPop: shell.canPop && !_contentCanPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_contentCanPop) {
          _content.currentState!.pop();
          setState(() {});
        } else {
          shell.handleBack();
        }
      },
      child: RoomKnocks(
        child: switch (AppLayout.on(context)) {
          AppLayout.desktop => _buildWide(context),
          final layout => _buildCompact(context, layout),
        },
      ),
    );
  }

  bool _panelLyrics = false;
  bool _panelQueue = false;
  bool _open = false;
  bool _maxed = false;
  double _width = panelWidth;
  double _growFrom = 0;
  bool _growOver = false;
  Curve _growCurve = LyricsStage.glide;
  late final AnimationController _morph;
  late final AnimationController _grow;
  final _panelKey = GlobalKey();

  static const tabShift = 16.0;
  static const panelTop = 30.0;
  static const menuGap = 16.0;
  static const leastSearch = 220.0;
  static const panelWidth = 400.0;
  static const minContent = 420.0;
  static const minLyrics = 480.0;
  static const pillGap = 16.0;
  static const veilDuration = Duration(milliseconds: 250);
  static const openDuration = Duration(milliseconds: 560);
  static const closeDuration = Duration(milliseconds: 420);
  static const morphCurve = Cubic(0.22, 1, 0.36, 1);
  static const growDuration = Duration(milliseconds: 480);
  static const shrinkDuration = Duration(milliseconds: 420);

  double _least(double available) =>
      math.min(_panelLyrics ? minLyrics : panelWidth, available);

  double _panelWidthFor(double available) {
    if (_maxed) return available;
    return _width.clamp(_least(available), available);
  }

  double _restoredWidth(double available) {
    final width = _width >= available - 1 ? panelWidth : _width;
    return width.clamp(_least(available), available);
  }

  double _toPixels(double value) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return (value * ratio).round() / ratio;
  }

  double _shownWidth(double available) {
    final rest = _panelWidthFor(available);
    if (_grow.value >= 1) return rest;
    final t = _growCurve.transform(_grow.value);
    return _toPixels(lerpDouble(math.min(_growFrom, available), rest, t)!);
  }

  bool _coverBeside(double available, double width) =>
      width >= math.min(MusicPlayerPage.coverBesideLyrics, available) - 1;

  void _savePanel() => context.read<SettingsController?>()?.setPlayerPanel(
    open: _open,
    width: _width,
    max: _maxed,
  );

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _openPanel(PanelView view) {
    setState(() {
      _panelLyrics = view == PanelView.lyrics;
      _panelQueue = view == PanelView.queue;
      _open = true;
    });
    if (_still) {
      _morph.value = 1;
    } else {
      _morph.animateTo(1, duration: openDuration, curve: morphCurve);
    }
    _savePanel();
  }

  void _collapsePanel() {
    setState(() {
      _open = false;
      _panelQueue = false;
    });
    if (_still) {
      _morph.value = 0;
    } else {
      _morph.animateTo(0, duration: closeDuration, curve: morphCurve);
    }
    _savePanel();
  }

  void _changeWidth(
    double available,
    VoidCallback change, {
    bool over = false,
  }) {
    final from = _shownWidth(available);
    final before = _panelWidthFor(available);
    setState(change);
    final to = _panelWidthFor(available);
    if ((to - before).abs() < 1) return;
    if (_still) {
      _grow.value = 1;
      return;
    }
    _growOver = over || (_growOver && _grow.value < 1);
    _growFrom = from;
    _growCurve = !over && to > from ? LyricsStage.ease : LyricsStage.glide;
    _grow.duration = to > from ? growDuration : shrinkDuration;
    _grow.forward(from: 0);
  }

  void _toggleMax(double available) {
    final full = _panelWidthFor(available) >= available - 1;
    _changeWidth(available, over: true, () {
      _maxed = !full;
      if (full && _width >= available - 1) _width = panelWidth;
    });
    _savePanel();
  }

  void _holdWidth(double available) {
    if (_grow.value >= 1) return;
    setState(() {
      _width = _shownWidth(available).clamp(_least(available), available);
      _maxed = false;
      _grow.value = 1;
    });
  }

  Widget _wideContent(BuildContext context, double bottom) {
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(padding: mq.padding.copyWith(top: 32, bottom: bottom)),
      child: DesktopShell(
        navigator: _content,
        child: HeroControllerScope(
          controller: _heroes,
          child: Navigator(
            key: _content,
            observers: [_observer],
            onGenerateRoute: (_) => PageRouteBuilder(
              transitionDuration: Duration.zero,
              pageBuilder: (context, _, _) => Builder(
                builder: (context) {
                  context.watch<ShellController>();
                  return _buildPages(AppLayout.desktop);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWide(BuildContext context) {
    final hasSong = context.select<PlayerController, bool>((p) => p.hasSong);
    context.select<WindowHub?, bool>((h) => h?.detached ?? false);
    final shell = context.read<ShellController>();
    final side = _observer.lastOf(const {
      ScreenMotion.yoru,
      ScreenMotion.settings,
      ScreenMotion.room,
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Row(
        children: [
          SideNavbar(
            currentIndex: side == null ? shell.index : -1,
            yoruSelected: side == ScreenMotion.yoru,
            settingsSelected: side == ScreenMotion.settings,
            roomSelected: side == ScreenMotion.room,
            libraryView: side == null ? shell.libraryView.value : null,
            onLibraryView: (v) {
              _selectWide(ShellController.libraries);
              shell.libraryView.value = v;
            },
            onSelect: _selectWide,
            onYoruTap: _openYoru,
            onSettingsTap: _openSettings,
            onRoomTap: _openRoom,
          ),
          Expanded(
            child: SafeArea(
              left: false,
              child: LayoutBuilder(
                builder: (context, c) {
                  final bar = hasSong && side == null && !_open;
                  final content = _wideContent(
                    context,
                    bar ? PlayerPill.height + pillGap * 2 : 0,
                  );
                  final panel = _panel(c.maxWidth, backdrop: true);
                  final bare = _panel(c.maxWidth, backdrop: false);
                  return AnimatedBuilder(
                    animation: Listenable.merge([_morph, _grow]),
                    builder: (context, _) => _wideStage(
                      c.biggest,
                      hasSong,
                      side,
                      content: content,
                      panel: panel,
                      bare: bare,
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel(double w, {required bool backdrop}) {
    final rest = _panelWidthFor(w);
    return MusicPlayerPage(
      key: _panelKey,
      panel: true,
      backdrop: backdrop,
      coverBeside: _coverBeside(w, rest),
      lyrics: _panelLyrics,
      onLyrics: () => _changeWidth(w, () => _panelLyrics = !_panelLyrics),
      queue: _panelQueue,
      onQueue: () => setState(() => _panelQueue = !_panelQueue),
      maxed: rest >= w - 1,
      onMax: () => _toggleMax(w),
      onCollapse: _collapsePanel,
      onDetach: _hub?.detach,
    );
  }

  Widget _wideStage(
    Size area,
    bool hasSong,
    ScreenMotion? side, {
    required Widget content,
    required Widget panel,
    required Widget bare,
  }) {
    final w = area.width;
    final h = area.height;
    final rest = _panelWidthFor(w);
    final width = _shownWidth(w);
    final full = rest >= w - 1;
    final growing = _grow.value < 1;
    final over = full || (growing && _growOver);
    final t = hasSong ? _morph.value : 0.0;
    final moving = t > 0 && t < 1;
    final beside = over ? _restoredWidth(w) : width;
    final contentRight = over && moving
        ? 0.0
        : lerpDouble(0, math.min(beside, w - minContent), t)!;
    final hidden = t >= 1 && full && !growing;
    final pillWidth = math.min(w - pillGap * 2, PlayerPill.maxWidth);
    final pillRect = Rect.fromLTWH(
      (w - pillWidth) / 2,
      h - pillGap - PlayerPill.height,
      pillWidth,
      PlayerPill.height,
    );
    final panelRect = Rect.fromLTWH(w - width, 0, width, h);
    final between = Rect.lerp(pillRect, panelRect, t)!;
    final shape = Rect.fromLTRB(
      _toPixels(between.left),
      _toPixels(between.top),
      _toPixels(between.right),
      _toPixels(between.bottom),
    );
    final radius = lerpDouble(PlayerPill.height / 2, 0, t)!;
    final fill = Curves.easeOut.transform(const Interval(0, 0.4).transform(t));
    final pillFade = side == null
        ? 1 - Curves.easeOut.transform(const Interval(0, 0.3).transform(t))
        : 0.0;
    final panelFade = Curves.easeInOut.transform(
      const Interval(0.4, 0.95).transform(t),
    );

    final reach = growing && _growOver;
    Widget stretched(Widget child) => PanelStretch(
      pending: rest - width,
      least: reach ? _restoredWidth(w) - width : 0,
      most: reach ? w - width : 0,
      child: child,
    );

    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          right: contentRight,
          child: Offstage(offstage: hidden, child: content),
        ),
        if (hasSong && t == 0 && side == null)
          Positioned(
            left: pillRect.left,
            width: pillRect.width,
            bottom: pillGap,
            child: PlayerPill(
              onOpen: _openPanel,
              room: h - pillGap * 2,
              onDock: (_hub?.detached ?? false) ? _hub!.dock : null,
            ),
          ),
        if (hasSong && t >= 1)
          Positioned.fromRect(
            rect: panelRect,
            child: ClipRect(
              clipBehavior: growing ? Clip.hardEdge : Clip.none,
              child: stretched(panel),
            ),
          ),
        if (hasSong && moving)
          Positioned.fromRect(
            rect: shape,
            child: IgnorePointer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Positioned.fill(
                      child: ColoredBox(color: Color(0xF0262626)),
                    ),
                    Positioned.fill(
                      child: Opacity(
                        opacity: fill,
                        child: const PlayerBackdrop(),
                      ),
                    ),
                    if (pillFade > 0)
                      Positioned(
                        left: pillRect.left - shape.left,
                        top: pillRect.top - shape.top,
                        width: pillRect.width,
                        height: pillRect.height,
                        child: Opacity(
                          opacity: pillFade,
                          child: PlayerPill(onOpen: _openPanel, bare: true),
                        ),
                      ),
                    if (panelFade > 0)
                      Positioned(
                        left: panelRect.left - shape.left,
                        top: panelRect.top - shape.top,
                        width: width,
                        height: h,
                        child: Opacity(
                          opacity: panelFade,
                          child: stretched(bare),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        if (hasSong && t >= 1)
          Positioned(
            left: w - width,
            top: 0,
            bottom: 0,
            width: 12,
            child: PanelResizer(
              onStart: () => _holdWidth(w),
              onDrag: (dx) => setState(() {
                _width = (_panelWidthFor(w) - dx).clamp(_least(w), w);
                _maxed = false;
              }),
              onEnd: _savePanel,
            ),
          ),
      ],
    );
  }

  Widget _buildCompact(BuildContext context, AppLayout layout) {
    final mini = layout == AppLayout.mini;
    final mq = MediaQuery.of(context);
    final headerBottom = mq.padding.top + TopNavBar.height;
    final hasSong = context.select<PlayerController, bool>((p) => p.hasSong);
    final pill = MiniPill.extent(context, hasSong: hasSong);
    final keyboard = mq.viewInsets.bottom;
    final shell = context.read<ShellController>();
    if (mini && shell.menuOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => shell.closeMenu());
    }

    return MiniShell(
      child: Scaffold(
        backgroundColor: AppColors.background,
        extendBody: true,
        bottomNavigationBar: mini
            ? const MiniPill()
            : BottomNavbar(
                currentIndex: shell.dockIndex,
                onTap: shell.select,
                onSearchTap: shell.toggleSearch,
              ),
        body: Stack(
          children: [
            Positioned(
              left: 0,
              top: mini ? mq.padding.top : 0,
              right: 0,
              bottom: 0,
              child: MediaQuery(
                data: mq.copyWith(
                  padding: mini
                      ? EdgeInsets.only(bottom: pill > keyboard ? pill : 0)
                      : mq.padding.copyWith(
                          top: headerBottom,
                          bottom: BottomNavbar.extent(
                            context,
                            hasSong: hasSong,
                          ),
                        ),
                ),
                child: _buildPages(layout),
              ),
            ),
            if (!mini)
              ..._phonePanels(
                mq.size.height,
                headerBottom,
                BottomNavbar.extent(context, hasSong: hasSong),
                shell,
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _phonePanels(
    double height,
    double headerBottom,
    double dock,
    ShellController shell,
  ) {
    final top = headerBottom + panelTop;
    final menuTop = headerBottom + menuGap;
    final menu = math.min(
      height,
      menuTop + _MenuTile.heightOn(context) * ShellPage.menu.length + menuGap,
    );
    final search = math.min(height, math.max(height * 0.6, top + leastSearch));
    double behindDock(double panel) => math.max(0, panel - (height - dock));
    return [
      Positioned.fill(
        child: IgnorePointer(
          ignoring: !shell.panelOpen,
          child: AnimatedOpacity(
            opacity: shell.panelOpen ? 1 : 0,
            duration: veilDuration,
            curve: Curves.easeOut,
            child: GestureDetector(
              onTap: shell.closePanels,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: Container(color: Colors.black.withValues(alpha: 0.4)),
              ),
            ),
          ),
        ),
      ),
      _DropPanel(
        open: shell.menuOpen,
        height: menu,
        top: menuTop,
        duration: const Duration(milliseconds: 500),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: menuGap + behindDock(menu)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final page in ShellPage.menu)
                _MenuTile(
                  page: page,
                  onTap: () {
                    shell.closePanels();
                    _openPage(page);
                  },
                ),
            ],
          ),
        ),
      ),
      _DropPanel(
        open: shell.searchOpen,
        height: search,
        top: top,
        duration: const Duration(milliseconds: 700),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: SearchView(key: _search, active: shell.searchOpen),
        ),
      ),
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: TopNavBar(
          solid: shell.panelOpen,
          title: shell.searchOpen
              ? context.l.navSearch
              : shell.menuOpen
              ? context.l.navSettings
              : _title(shell.index),
          onMenuTap: shell.toggleMenu,
          onYoruTap: _openYoru,
        ),
      ),
    ];
  }
}

class _DropPanel extends StatelessWidget {
  const _DropPanel({
    required this.open,
    required this.height,
    required this.top,
    required this.duration,
    required this.child,
  });

  final bool open;
  final double height;
  final double top;
  final Duration duration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedPositioned(
      duration: duration,
      curve: Curves.easeOutCubic,
      top: open ? 0 : -height - 8,
      left: 0,
      right: 0,
      height: height,
      child: Container(
        padding: EdgeInsets.only(top: top, left: 24, right: 24),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
        ),
        child: child,
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.page, required this.onTap});

  static double heightOn(BuildContext context) =>
      28 + math.max(24, MediaQuery.textScalerOf(context).scale(16) * 1.5);

  final ShellPage page;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: heightOn(context),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            Icon(page.icon, color: Colors.white70, size: 24),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                page.label(context.l),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontFamily: 'Inter',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PanelResizer extends StatelessWidget {
  const PanelResizer({
    super.key,
    required this.onStart,
    required this.onDrag,
    required this.onEnd,
  });

  final VoidCallback onStart;
  final ValueChanged<double> onDrag;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => onStart(),
        onHorizontalDragUpdate: (d) => onDrag(d.delta.dx),
        onHorizontalDragEnd: (_) => onEnd(),
        onHorizontalDragCancel: onEnd,
        child: Center(
          child: Container(
            width: 4,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}

class _ContentObserver extends NavigatorObserver {
  _ContentObserver(this.onChange);

  final VoidCallback onChange;
  final _stack = <Route<dynamic>>[];

  ScreenMotion? lastOf(Set<ScreenMotion> motions) {
    for (final r in _stack.reversed) {
      if (r is MotionRoute && motions.contains(r.motion)) return r.motion;
    }
    return null;
  }

  void _changed() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => onChange());

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.add(route);
    _changed();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _changed();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _changed();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : _stack.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) {
      _stack[i] = newRoute;
    } else if (oldRoute != null) {
      _stack.remove(oldRoute);
    }
    _changed();
  }
}
