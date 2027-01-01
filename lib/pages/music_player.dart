import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';

import '../app/format.dart';
import '../app/layout.dart';
import '../app/motion.dart';
import '../app/theme.dart';
import '../models/lyrics.dart';
import '../models/song.dart';
import '../providers/collections_controller.dart';
import '../providers/notice_controller.dart';
import '../providers/player_controller.dart';
import '../providers/settings_controller.dart';
import '../providers/yoru_controller.dart';
import '../services/audio_output.dart';
import '../services/covers/blurred_cover.dart';
import '../easter_eggs/ambient/snow_ledge.dart';
import '../easter_eggs/ambient/snow_words.dart';
import '../easter_eggs/phone.dart';
import '../easter_eggs/egg_entry.dart';
import '../easter_eggs/lyric_effects.dart';
import '../easter_eggs/player_effects.dart';
import '../easter_eggs/ambient/pulse.dart';
import '../easter_eggs/stickers.dart';
import '../services/metadata/audio_quality.dart';
import '../services/lyrics/lyrics_service.dart';
import '../widgets/app_glass.dart';
import '../widgets/context_menu.dart';
import '../widgets/bottom_navbar.dart';
import '../widgets/cover_art.dart';
import '../widgets/cover_swipe.dart';
import '../widgets/desktop_shell.dart';
import '../widgets/faded_edges.dart';
import '../widgets/glass_popup.dart';
import '../widgets/menu_actions.dart';
import '../widgets/note_sheet.dart';
import '../widgets/player_morph.dart';
import '../widgets/side_slots.dart';
import '../widgets/song_credit.dart';
import '../widgets/tips.dart';
import 'room.dart';
import '../l10n/l10n.dart';

class MusicPlayerPage extends StatefulWidget {
  const MusicPlayerPage({
    super.key,
    this.panel = false,
    this.lyrics,
    this.onLyrics,
    this.coverBeside = false,
    this.queue,
    this.onQueue,
    this.maxed = false,
    this.onMax,
    this.onCollapse,
    this.onDetach,
    this.backdrop = true,
    this.first = PanelView.cover,
  });

  static const coverBesideLyrics = 860.0;

  final bool panel;
  final bool? lyrics;
  final VoidCallback? onLyrics;
  final bool coverBeside;
  final bool? queue;
  final VoidCallback? onQueue;
  final bool maxed;
  final VoidCallback? onMax;
  final VoidCallback? onCollapse;
  final VoidCallback? onDetach;
  final bool backdrop;
  final PanelView first;

  static Future<void> open(
    BuildContext context, {
    PanelView view = PanelView.cover,
  }) async {
    if (DesktopShell.maybeOf(context) != null) return;
    await PlayerRoute.open(
      context,
      (key) => MusicPlayerPage(key: key, first: view),
    );
  }

  @override
  State<MusicPlayerPage> createState() => _MusicPlayerPageState();
}

class _MusicPlayerPageState extends State<MusicPlayerPage> {
  static const _paneGap = 32.0;
  static const _sideWidth = 420.0;

  final _stageKey = GlobalKey();
  final _swiping = ValueNotifier<bool>(false);
  late bool _lyrics = widget.first == PanelView.lyrics;
  late bool _queue = widget.first == PanelView.queue;
  bool _sideways = false;
  bool _sideQueue = false;
  PlayerMorphState? _morph;

  @override
  void initState() {
    super.initState();
    if (widget.panel) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _morph == null) _hint();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sideways = AppLayout.on(context) != AppLayout.phone;
    if (!_sideways) _queue = false;
    final morph = PlayerMorph.maybeOf(context);
    if (morph == _morph) return;
    _morph?.settled.removeListener(_onSettled);
    _morph = morph?..settled.addListener(_onSettled);
  }

  @override
  void dispose() {
    _morph?.settled.removeListener(_onSettled);
    _swiping.dispose();
    super.dispose();
  }

  void _onSettled() {
    if (_morph?.settled.value ?? false) _hint();
  }

  void _hint() =>
      Tip.closePlayer.showOnce(context) || Tip.swipeCover.showOnce(context);

  bool get _showLyrics => widget.lyrics ?? _lyrics;

  bool get _showQueue => widget.queue ?? _queue;

  void _setQueue(bool on) {
    if (_showQueue == on) return;
    final onQueue = widget.onQueue;
    if (onQueue != null) {
      onQueue();
    } else {
      setState(() => _queue = on);
    }
  }

  void _toggleLyrics() {
    if (_showQueue) {
      _setQueue(false);
      if (_showLyrics) return;
    }
    final onLyrics = widget.onLyrics;
    if (onLyrics != null) {
      onLyrics();
    } else {
      setState(() => _lyrics = !_lyrics);
    }
  }

  void _toggleQueue() => _setQueue(!_showQueue);

  Widget _stage(
    Widget stage, {
    Key? key,
    bool queue = false,
    double queueEnd = 0,
  }) => AnimatedSwitcher(
    key: key,
    duration: const Duration(milliseconds: 360),
    reverseDuration: const Duration(milliseconds: 200),
    switchInCurve: LyricsStage.ease,
    switchOutCurve: Curves.easeIn,
    layoutBuilder: (current, previous) =>
        Stack(fit: StackFit.expand, children: [...previous, ?current]),
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.025),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    ),
    child: queue
        ? MorphReveal(
            key: const ValueKey('queue'),
            child: Padding(
              padding: EdgeInsets.only(bottom: queueEnd),
              child: QueueList(inset: 16, onPicked: () => _setQueue(false)),
            ),
          )
        : stage,
  );

  Widget _upright(Song song) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: PlayerMotion.side),
    child: Column(
      children: [
        const MorphReveal(child: _Grabber()),
        Expanded(
          child: _stage(
            key: _stageKey,
            LyricsStage(
              key: const ValueKey('stage'),
              lyricsOn: _showLyrics,
              cover: _CoverPanel(song: song, swiping: _swiping),
              lyrics: MorphReveal(child: PlayerLyrics(song: song)),
            ),
          ),
        ),
        MorphReveal(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              const PlayerSeekBar(),
              const SizedBox(height: 8),
              const _Controls(),
              const SizedBox(height: 16),
              _BottomRow(
                song: song,
                lyricsOn: _showLyrics,
                onLyrics: _toggleLyrics,
              ),
              _YoruCaption(lyricsOn: _showLyrics),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _lying(Song song) {
    final queue = _showQueue;
    final lyrics = _showLyrics && !queue;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PlayerMotion.side,
            12,
            PlayerMotion.side,
            8,
          ),
          child: Row(
            children: [
              Expanded(
                child: _stage(
                  key: _stageKey,
                  queue: queue,
                  LyricsStage(
                    key: const ValueKey('stage'),
                    lyricsOn: lyrics,
                    cover: _CoverPanel(
                      song: song,
                      title: false,
                      swiping: _swiping,
                    ),
                    lyrics: MorphReveal(
                      child: PlayerLyrics(song: song, title: false),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: _paneGap),
              Expanded(
                child: MorphReveal(
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: LayoutBuilder(
                      builder: (context, c) => Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: math.min(c.maxWidth, _sideWidth),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _TitleRow(song: song),
                                _SongNote(song: song),
                                const SizedBox(height: 12),
                                const PlayerSeekBar(),
                                const SizedBox(height: 4),
                                const _Controls(),
                                const SizedBox(height: 8),
                                _BottomRow(
                                  song: song,
                                  lyricsOn: lyrics,
                                  onLyrics: _toggleLyrics,
                                  queueOn: queue,
                                  onQueue: _toggleQueue,
                                ),
                                _YoruCaption(lyricsOn: lyrics),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const Align(
          alignment: Alignment.topCenter,
          child: MorphReveal(child: _Grabber()),
        ),
      ],
    );
  }

  Widget _panelBody(Song song) {
    final queue = _showQueue;
    final lyrics = _showLyrics && !queue;
    if (queue || lyrics) _sideQueue = queue;
    final onCollapse = widget.onCollapse;
    final onMax = widget.onMax;
    final onDetach = widget.onDetach;
    return EggStickerStage(
      coverShown: true,
      child: Stack(
        children: [
          if (widget.backdrop)
            Positioned.fill(child: _Backdrop(coverKey: song.coverKey)),
          SafeArea(
            left: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                onCollapse == null ? 24 : 8,
                24,
                0,
              ),
              child: Column(
                children: [
                  if (onCollapse != null)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (onDetach != null)
                          IconButton(
                            tooltip: context.l.detachPlayer,
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 20,
                              color: Colors.white70,
                            ),
                            onPressed: onDetach,
                          ),
                        if (onMax != null)
                          IconButton(
                            tooltip: widget.maxed
                                ? context.l.restore
                                : context.l.maximize,
                            icon: Icon(
                              widget.maxed
                                  ? Icons.close_fullscreen_rounded
                                  : Icons.open_in_full_rounded,
                              size: 20,
                              color: Colors.white70,
                            ),
                            onPressed: onMax,
                          ),
                        IconButton(
                          tooltip: context.l.backToBar,
                          icon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: Colors.white70,
                          ),
                          onPressed: onCollapse,
                        ),
                      ],
                    ),
                  Expanded(
                    child: PanelStage(
                      wide: widget.coverBeside,
                      sideOn: lyrics || queue,
                      cover: _CoverPanel(
                        song: song,
                        steady: true,
                        title: false,
                      ),
                      title: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 16),
                          _TitleRow(song: song),
                          _SongNote(song: song),
                        ],
                      ),
                      transport: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PlayerSeekBar(),
                          SizedBox(height: 8),
                          _Controls(),
                        ],
                      ),
                      caption: _YoruCaption(lyricsOn: lyrics),
                      bar: (gathered) => _BottomRow(
                        song: song,
                        lyricsOn: lyrics,
                        onLyrics: _toggleLyrics,
                        queueOn: queue,
                        onQueue: _toggleQueue,
                        gathered: gathered,
                      ),
                      side: ({required wide, required scale}) => _stage(
                        queue: _sideQueue,
                        queueEnd: wide ? _BottomRow.slot + 28 : 0,
                        SizedLyrics(
                          key: const ValueKey('words'),
                          scale: scale,
                          child: PlayerLyrics(
                            song: song,
                            title: !wide,
                            air: wide ? 1 : 0,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final song = context
        .select<PlayerController, (Song?, int)>((p) => (p.current, p.revision))
        .$1;
    if (widget.panel) {
      return Material(
        color: widget.backdrop ? AppColors.background : Colors.transparent,
        child: song == null
            ? const _NothingPlaying()
            : RepaintBoundary(child: _panelBody(song)),
      );
    }

    final settled = _morph?.settled;
    final coverOn = !_showLyrics && !_showQueue;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SizedBox.expand(
        child: song == null
            ? const ColoredBox(
                color: AppColors.background,
                child: _NothingPlaying(),
              )
            : ListenableBuilder(
                listenable: Listenable.merge([_swiping, settled]),
                builder: (context, content) => EggStickerStage(
                  coverShown:
                      coverOn && !_swiping.value && (settled?.value ?? true),
                  child: content!,
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: _Backdrop(coverKey: song.coverKey, soft: true),
                      ),
                    ),
                    Positioned.fill(
                      child: MorphGround(
                        coverLeaves: coverOn && EggPhone.of(context) == null,
                      ),
                    ),
                    SafeArea(child: _sideways ? _lying(song) : _upright(song)),
                  ],
                ),
              ),
      ),
    );
  }
}

class PanelStretch extends InheritedWidget {
  const PanelStretch({super.key, this.pending = 0, required super.child});

  final double pending;

  static double pendingOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PanelStretch>()?.pending ?? 0;

  @override
  bool updateShouldNotify(PanelStretch old) => pending != old.pending;
}

class LyricsStage extends StatefulWidget {
  const LyricsStage({
    super.key,
    required this.cover,
    required this.lyrics,
    this.lyricsOn = true,
  });

  static const duration = Duration(milliseconds: 520);
  static const toggle = Duration(milliseconds: 480);
  static const back = 0.85;
  static const swap = 0.3;
  static const ease = Cubic(0.22, 1, 0.36, 1);
  static const glide = Cubic(0.3, 0.15, 0.2, 1);

  static double coverOut(double s) => const Interval(0, 0.55).transform(s);

  static double lyricsIn(double s) => const Interval(0.3, 1).transform(s);

  static void play(AnimationController show, {required bool on}) =>
      show.animateTo(
        on ? 1 : 0,
        duration: on ? toggle : toggle * back,
        curve: on ? ease : glide,
      );

  final bool lyricsOn;
  final Widget cover;
  final Widget lyrics;

  @override
  State<LyricsStage> createState() => _LyricsStageState();
}

class _LyricsStageState extends State<LyricsStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _show = AnimationController(
    vsync: this,
    duration: LyricsStage.toggle,
    value: widget.lyricsOn ? 1 : 0,
  );

  @override
  void didUpdateWidget(LyricsStage old) {
    super.didUpdateWidget(old);
    if (old.lyricsOn == widget.lyricsOn) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _show.value = widget.lyricsOn ? 1 : 0;
    } else {
      LyricsStage.play(_show, on: widget.lyricsOn);
    }
  }

  @override
  void dispose() {
    _show.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _show,
    builder: (context, _) {
      final s = _show.value;
      final out = LyricsStage.coverOut(s);
      final lyricsIn = LyricsStage.lyricsIn(s);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          if (s < 1)
            Positioned.fill(
              key: const ValueKey('cover'),
              child: Opacity(
                opacity: 1 - out,
                child: Transform.scale(
                  scale: 1 - 0.05 * out,
                  child: widget.cover,
                ),
              ),
            ),
          if (s > 0)
            Positioned.fill(
              key: const ValueKey('lyrics'),
              child: Opacity(
                opacity: lyricsIn,
                child: Transform.translate(
                  offset: Offset(0, 20 * (1 - lyricsIn)),
                  child: widget.lyrics,
                ),
              ),
            ),
        ],
      );
    },
  );
}

class WideCard {
  const WideCard._(this.left, this.width, this.wordsLeft, this.wordsWidth);

  factory WideCard.of(Size area, {double? cover}) {
    final width = cover ?? math.max(leastWidth, coverFor(area, 0, aside: true));
    final gap = width * 0.27;
    final t = ((area.width - 800) / 600).clamp(0.0, 1.0);
    final margin = area.width * lerpDouble(0.04, 0.12, t)!;
    final words = math.max(
      0.0,
      math.min(area.width - margin * 2 - width - gap, width * 1.45),
    );
    final left = (area.width - width - gap - words) / 2;
    return WideCard._(left, width, left + width + gap, words);
  }

  static const leastWidth = 300.0;
  static const leastCover = 120.0;
  static const anchor = 0.42;
  static const fullScale = Size(364, 571);
  static const mostScale = 2.6;

  final double left;
  final double width;
  final double wordsLeft;
  final double wordsWidth;

  static double coverFor(Size area, double around, {required bool aside}) {
    final wanted = aside
        ? math.min(area.width * 0.31, area.height * 0.5)
        : math.min(area.width * 0.42, area.height * 0.58);
    return math.max(leastCover, math.min(wanted, area.height - around - 16));
  }

  static double lyricsScale(Size slot) => math
      .min(slot.width / fullScale.width, slot.height / fullScale.height)
      .clamp(1.0, mostScale)
      .toDouble();
}

class SizedLyrics extends StatelessWidget {
  const SizedLyrics({super.key, required this.scale, required this.child});

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: scale == 1
          ? media
          : media.copyWith(
              textScaler: TextScaler.linear(media.textScaler.scale(1) * scale),
            ),
      child: child,
    );
  }
}

enum _Part { cover, side, title, transport, caption, bar }

class PanelStage extends StatefulWidget {
  const PanelStage({
    super.key,
    required this.wide,
    required this.sideOn,
    required this.cover,
    required this.title,
    required this.transport,
    required this.caption,
    required this.bar,
    required this.side,
  });

  final bool wide;
  final bool sideOn;
  final Widget cover;
  final Widget title;
  final Widget transport;
  final Widget caption;
  final Widget Function(double gathered) bar;
  final Widget Function({required bool wide, required double scale}) side;

  @override
  State<PanelStage> createState() => _PanelStageState();
}

class _PanelStageState extends State<PanelStage> with TickerProviderStateMixin {
  late final AnimationController _gather = AnimationController(
    vsync: this,
    duration: LyricsStage.duration,
    value: widget.wide ? 1 : 0,
  )..addStatusListener(_onGather);
  late final AnimationController _show = AnimationController(
    vsync: this,
    duration: LyricsStage.toggle,
    value: widget.sideOn ? 1 : 0,
  );
  bool _appears = false;
  double _wide = 0;
  double _narrow = 0;

  void _onGather(AnimationStatus status) {
    if (!status.isAnimating) _appears = false;
  }

  @override
  void didUpdateWidget(PanelStage old) {
    super.didUpdateWidget(old);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (old.sideOn != widget.sideOn) {
      if (still) {
        _show.value = widget.sideOn ? 1 : 0;
      } else {
        LyricsStage.play(_show, on: widget.sideOn);
      }
    }
    if (old.wide == widget.wide) return;
    if (still) {
      _gather.value = widget.wide ? 1 : 0;
      return;
    }
    if (!_gather.isAnimating) _appears = _show.value > 0.9;
    _gather.animateTo(
      widget.wide ? 1 : 0,
      duration: widget.wide
          ? LyricsStage.duration
          : LyricsStage.duration * LyricsStage.back,
      curve: LyricsStage.glide,
    );
  }

  @override
  void dispose() {
    _gather.dispose();
    _show.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pending = PanelStretch.pendingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final rest = box.maxWidth + pending;
        if (widget.wide) {
          _wide = rest;
        } else {
          _narrow = rest;
        }
        return AnimatedBuilder(
          animation: Listenable.merge([_gather, _show]),
          builder: (context, _) => _parts(box.biggest, rest),
        );
      },
    );
  }

  Widget _parts(Size size, double rest) {
    const swap = LyricsStage.swap;
    final g = _gather.value;
    final s = _show.value;
    final out = LyricsStage.coverOut(s);
    final lyricsIn = LyricsStage.lyricsIn(s);
    final wide = _wide > 0 ? _wide : rest;
    final placed = g >= swap;
    final settle = const Interval(0.6, 1).transform(g);
    final double cover;
    final double coverScale;
    if (_appears) {
      cover = Curves.easeOutCubic.transform(
        const Interval(0.15, 1).transform(g),
      );
      coverScale = 0.94 + 0.06 * cover;
    } else {
      cover = lerpDouble(1 - out, 1, g)!;
      coverScale = lerpDouble(1 - 0.05 * out, 1, g)!;
    }
    final slot = Size(
      WideCard.of(Size(wide, size.height)).wordsWidth,
      size.height,
    );
    final sideFade = placed ? settle : 1 - Curves.easeIn.transform(g / swap);
    return CustomMultiChildLayout(
      delegate: _PanelLayout(
        gathered: g,
        aside: s,
        appears: _appears,
        placed: placed,
        slide: placed ? 18 * (1 - settle) : 0,
        lift: placed ? 0 : 20 * (1 - lyricsIn),
        wide: wide,
        narrow: _narrow > 0 ? _narrow : rest,
        rest: rest,
      ),
      children: [
        if (cover > 0)
          LayoutId(
            key: const ValueKey(_Part.cover),
            id: _Part.cover,
            child: Opacity(
              opacity: cover,
              child: Transform.scale(scale: coverScale, child: widget.cover),
            ),
          ),
        if (s > 0)
          LayoutId(
            key: const ValueKey(_Part.side),
            id: _Part.side,
            child: Opacity(
              opacity: (lyricsIn * sideFade).clamp(0.0, 1.0),
              child: widget.side(
                wide: placed,
                scale: placed ? WideCard.lyricsScale(slot) : 1,
              ),
            ),
          ),
        if (cover > 0)
          LayoutId(
            key: const ValueKey(_Part.title),
            id: _Part.title,
            child: Opacity(opacity: cover, child: widget.title),
          ),
        LayoutId(
          key: const ValueKey(_Part.transport),
          id: _Part.transport,
          child: widget.transport,
        ),
        LayoutId(
          key: const ValueKey(_Part.caption),
          id: _Part.caption,
          child: Opacity(opacity: (2 * g - 1).abs(), child: widget.caption),
        ),
        LayoutId(
          key: const ValueKey(_Part.bar),
          id: _Part.bar,
          child: widget.bar(g),
        ),
      ],
    );
  }
}

class _PanelLayout extends MultiChildLayoutDelegate {
  _PanelLayout({
    required this.gathered,
    required this.aside,
    required this.appears,
    required this.placed,
    required this.slide,
    required this.lift,
    required this.wide,
    required this.narrow,
    required this.rest,
  });

  static const above = 48.0;
  static const end = 12.0;

  final double gathered;
  final double aside;
  final bool appears;
  final bool placed;
  final double slide;
  final double lift;
  final double wide;
  final double narrow;
  final double rest;

  @override
  void performLayout(Size size) {
    final w = size.width;
    final h = size.height;
    final g = gathered;
    final frame = g == 0 ? w : math.min(w, narrow);
    final frameX = w - frame;
    final wideX = w - wide;
    final area = Size(wide, h);
    final plan = WideCard.of(area);
    final covers = appears ? 1.0 : g;

    double mix(double a, double b, double t) => a + (b - a) * t;

    final alone = math.max(
      WideCard.leastWidth,
      WideCard.coverFor(area, 0, aside: false),
    );
    final card = mix(alone, plan.width, aside);
    final hasTitle = hasChild(_Part.title);
    final title = hasTitle
        ? layoutChild(
            _Part.title,
            BoxConstraints.tightFor(width: mix(frame, card, covers)),
          )
        : Size.zero;
    final transport = layoutChild(
      _Part.transport,
      BoxConstraints.tightFor(width: mix(frame, card, g)),
    );
    final caption = layoutChild(_Part.caption, BoxConstraints(maxWidth: frame));
    final bar = layoutChild(_Part.bar, BoxConstraints.tightFor(width: w));

    final around = 8 + title.height + 8 + transport.height + caption.height;
    final coverOff = WideCard.coverFor(area, around, aside: false);
    final coverOn = WideCard.coverFor(area, around, aside: true);
    final cover = mix(coverOff, coverOn, aside);
    final middle = wideX + mix(wide / 2, plan.left + plan.width / 2, aside);
    final cardTop = math.max(0.0, (h - above - cover - around) / 2);
    final cardLeft = middle - card / 2;

    final captionY = h - end - caption.height;
    final barY = captionY - bar.height;
    final transportY = barY - 16 - transport.height;
    final stageEnd = transportY - 12;
    final titleY = stageEnd - title.height;

    if (hasChild(_Part.cover)) {
      final from = Rect.fromLTWH(frameX, 0, frame, math.max(0, titleY));
      final to = Rect.fromLTWH(middle - cover / 2, cardTop, cover, cover + 16);
      final rect = Rect.lerp(from, to, covers)!;
      layoutChild(_Part.cover, BoxConstraints.tight(rect.size));
      positionChild(_Part.cover, rect.topLeft);
    }
    final cardTitle = cardTop + cover + 8;
    if (hasTitle) {
      positionChild(
        _Part.title,
        Offset(mix(frameX, cardLeft, covers), mix(titleY, cardTitle, covers)),
      );
    }
    final cardTransport = cardTitle + title.height + 8;
    positionChild(
      _Part.transport,
      Offset(mix(frameX, cardLeft, g), mix(transportY, cardTransport, g)),
    );
    positionChild(
      _Part.caption,
      Offset(
        mix(frameX + frame / 2, middle, g) - caption.width / 2,
        mix(captionY, cardTransport + transport.height, g),
      ),
    );
    positionChild(_Part.bar, Offset(0, mix(barY, h - 16 - bar.height, g)));

    if (!hasChild(_Part.side)) return;
    if (placed) {
      final away = (wide + alone) / 2 - plan.left - plan.width;
      layoutChild(_Part.side, BoxConstraints.tight(Size(plan.wordsWidth, h)));
      positionChild(
        _Part.side,
        Offset(wideX + plan.wordsLeft + away * (1 - aside) + slide, 0),
      );
    } else {
      final width = g == 0 ? rest : narrow;
      layoutChild(
        _Part.side,
        BoxConstraints.tight(Size(width, math.max(0, stageEnd))),
      );
      positionChild(_Part.side, Offset(w - width, lift));
    }
  }

  @override
  bool shouldRelayout(_PanelLayout old) =>
      gathered != old.gathered ||
      aside != old.aside ||
      appears != old.appears ||
      placed != old.placed ||
      slide != old.slide ||
      lift != old.lift ||
      wide != old.wide ||
      narrow != old.narrow ||
      rest != old.rest;
}

enum PanelView { cover, lyrics, queue }

class PlayerBackdrop extends StatelessWidget {
  const PlayerBackdrop({super.key, this.soft = false});

  final bool soft;

  @override
  Widget build(BuildContext context) {
    final song = context
        .select<PlayerController, (Song?, int)>((p) => (p.current, p.revision))
        .$1;
    if (song == null) return const ColoredBox(color: AppColors.background);
    return _Backdrop(coverKey: song.coverKey, soft: soft);
  }
}

class PlayerPill extends StatefulWidget {
  const PlayerPill({
    super.key,
    required this.onOpen,
    this.bare = false,
    this.mini = false,
    this.onDock,
    this.room = 0,
  });

  static const height = 76.0;
  static const miniHeight = 62.0;
  static const miniButtons = 3 * 48.0;
  static const extrasFrom = 210.0;
  static const fullFrom = 760.0;
  static const roomyFrom = 860.0;
  static const maxWidth = 900.0;
  static const queueHeight = 350.0;
  static const queueLeast = 160.0;
  static const queueRow = 64.0;
  static const queueRows = 4.5;
  static const openRadius = 28.0;
  static const stretch = Duration(milliseconds: 360);
  static const stretchCurve = Cubic(0.22, 1, 0.36, 1);

  final ValueChanged<PanelView> onOpen;
  final bool bare;
  final bool mini;
  final VoidCallback? onDock;
  final double room;

  static double sideFor(double width) => width >= roomyFrom
      ? 250
      : width >= fullFrom
      ? 210
      : 148;

  static double miniSideFor(double width) =>
      (width * 0.3).clamp(112.0, 250.0).toDouble();

  @override
  State<PlayerPill> createState() => _PlayerPillState();
}

class _PlayerPillState extends State<PlayerPill> {
  bool _queue = false;

  double get height => widget.mini ? PlayerPill.miniHeight : PlayerPill.height;

  ValueChanged<PanelView> get onOpen => widget.onOpen;

  VoidCallback? get onDock => widget.onDock;

  double get _queueRoom =>
      math.min(PlayerPill.queueHeight, widget.room - height);

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didUpdateWidget(PlayerPill old) {
    super.didUpdateWidget(old);
    if (onDock == null || _queueRoom < PlayerPill.queueLeast) _queue = false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (!_queue ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return false;
    }
    _closeQueue();
    return true;
  }

  void _closeQueue() {
    if (_queue) setState(() => _queue = false);
  }

  void _toggleQueue() {
    if (_queueRoom < PlayerPill.queueLeast) {
      unawaited(showQueueSheet(context));
      return;
    }
    setState(() => _queue = !_queue);
  }

  Widget _expanding(Widget content) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final room = math.max(_queueRoom, 0.0);
    return TapRegion(
      onTapOutside: _queue
          ? (_) {
              if (ModalRoute.of(context)?.isCurrent ?? true) _closeQueue();
            }
          : null,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: _queue ? 1 : 0),
        duration: still ? Duration.zero : PlayerPill.stretch,
        curve: PlayerPill.stretchCurve,
        builder: (context, t, _) => SizedBox(
          height: height + room * t,
          child: AppGlass.surface(
            shape: LiquidRoundedSuperellipse(
              borderRadius: lerpDouble(height / 2, PlayerPill.openRadius, t)!,
            ),
            child: Material(
              color: AppColors.background.withValues(
                alpha: lerpDouble(AppGlass.pillShade, 0.7, t),
              ),
              child: Stack(
                children: [
                  if (t > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: height,
                      height: room,
                      child: IgnorePointer(
                        ignoring: !_queue,
                        child: Opacity(
                          opacity: t.clamp(0, 1),
                          child: Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: QueueList(
                              onPicked: () {},
                              row: PlayerPill.queueRow,
                              rows: PlayerPill.queueRows,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: height,
                    child: content,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _below = TextStyle(
    color: Colors.white54,
    fontFamily: 'Inter',
    fontSize: 12,
  );

  Widget _label(BuildContext context, Song song) {
    return InkWell(
      borderRadius: BorderRadius.circular(height / 2),
      onTap: onDock ?? () => onOpen(PanelView.cover),
      child: Row(
        children: [
          if (widget.mini)
            PillCover(coverKey: song.coverKey)
          else
            CoverArt(coverKey: song.coverKey, size: 48, circle: true),
          SizedBox(width: widget.mini ? 10 : 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontFamily: 'Inter',
                    fontSize: widget.mini ? 14 : 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (onDock != null)
                  Text(
                    context.l.playerInWindow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _below.copyWith(color: Colors.white38),
                  )
                else
                  SongCredit(song, style: _below),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buttons(BuildContext context, Song song, double side) {
    final dock = onDock;
    return [
      if (dock == null)
        IconButton(
          tooltip: context.l.lyrics,
          icon: const Icon(Icons.lyrics_outlined, color: Colors.white70),
          onPressed: () => onOpen(PanelView.lyrics),
        ),
      IconButton(
        tooltip: context.l.queue,
        icon: Icon(
          Icons.queue_music_rounded,
          color: _queue ? Colors.white : Colors.white70,
        ),
        onPressed: () =>
            dock == null ? onOpen(PanelView.queue) : _toggleQueue(),
      ),
      if (dock != null) SongMenuButton(song: song, color: Colors.white70),
      if (!widget.mini || side >= PlayerPill.miniButtons)
        IconButton(
          tooltip: dock == null ? context.l.openPlayer : context.l.dockPlayer,
          icon: Icon(
            widget.mini
                ? Icons.keyboard_arrow_up_rounded
                : Icons.view_sidebar_outlined,
            color: Colors.white70,
          ),
          onPressed: dock ?? () => onOpen(PanelView.cover),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final song = context
        .select<PlayerController, (Song?, int)>((p) => (p.current, p.revision))
        .$1;
    if (song == null) return const SizedBox.shrink();
    unawaited(BlurredCover.of(song.coverKey));
    return LayoutBuilder(
      builder: (context, c) {
        final mini = widget.mini;
        final full = !mini && c.maxWidth >= PlayerPill.fullFrom;
        final side = mini
            ? PlayerPill.miniSideFor(c.maxWidth)
            : PlayerPill.sideFor(c.maxWidth);
        final pad = mini ? 10.0 : 14.0;
        final gap = full ? 20.0 : 8.0;
        final middle = c.maxWidth - 2 * (pad + side + gap);
        final content = Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Row(
            children: [
              SizedBox(width: side, child: _label(context, song)),
              SizedBox(width: gap),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      height: mini ? 22 : 28,
                      child: PlayerSeekBar(times: full),
                    ),
                    _PillControls(
                      extras: full || (mini && middle >= PlayerPill.extrasFrom),
                    ),
                  ],
                ),
              ),
              SizedBox(width: gap),
              SizedBox(
                width: side,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: _buttons(context, song, side),
                ),
              ),
            ],
          ),
        );
        if (widget.bare) return SizedBox(height: height, child: content);
        if (onDock != null) return _expanding(content);
        return GlassPill(
          height: height,
          shade: AppGlass.pillShade,
          child: content,
        );
      },
    );
  }
}

class _PillControls extends StatelessWidget {
  const _PillControls({required this.extras});

  final bool extras;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final (playing, hasNext, mayLead) = context
        .select<PlayerController, (bool, bool, bool)>(
          (p) => (p.isPlaying, p.hasNext, p.mayLead),
        );
    final slots = sideSlots(context);
    const tight = BoxConstraints.tightFor(width: 40, height: 34);
    final snug = IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return EggAccent(
      fallback: Colors.white,
      builder: (context, accent) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (extras)
            IconButton(
              tooltip: slots.left.tip,
              constraints: tight,
              padding: EdgeInsets.zero,
              style: snug,
              iconSize: 20,
              icon: Icon(
                slots.left.icon,
                color: slots.left.on ? accent : Colors.white38,
              ),
              onPressed: slots.left.onTap,
            ),
          IconButton(
            tooltip: context.l.previous,
            constraints: tight,
            padding: EdgeInsets.zero,
            style: snug,
            iconSize: 26,
            color: Colors.white,
            disabledColor: Colors.white30,
            icon: const Icon(Icons.fast_rewind_rounded),
            onPressed: mayLead ? player.previous : null,
          ),
          IconButton(
            tooltip: playing ? context.l.pause : context.l.play,
            constraints: const BoxConstraints.tightFor(width: 46, height: 34),
            padding: EdgeInsets.zero,
            style: snug,
            iconSize: 32,
            color: accent,
            icon: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
            onPressed: player.togglePlay,
          ),
          IconButton(
            tooltip: context.l.next,
            constraints: tight,
            padding: EdgeInsets.zero,
            style: snug,
            iconSize: 26,
            color: Colors.white,
            disabledColor: Colors.white30,
            icon: const Icon(Icons.fast_forward_rounded),
            onPressed: hasNext ? player.next : null,
          ),
          if (extras)
            IconButton(
              tooltip: slots.right.tip,
              constraints: tight,
              padding: EdgeInsets.zero,
              style: snug,
              iconSize: 20,
              icon: Icon(
                slots.right.icon,
                color: slots.right.on ? accent : Colors.white38,
              ),
              onPressed: slots.right.onTap,
            ),
        ],
      ),
    );
  }
}

class _NothingPlaying extends StatelessWidget {
  const _NothingPlaying();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        context.l.nothingPlaying,
        style: const TextStyle(color: Colors.white38, fontFamily: 'Inter'),
      ),
    );
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.coverKey, this.soft = false});

  final String coverKey;
  final bool soft;

  static Widget _picture(BlurredCover cover, [Animation<double>? opacity]) =>
      RawImage(
        image: cover.backdrop,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        opacity: opacity,
      );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<BlurredCover?>(
      future: BlurredCover.of(coverKey),
      initialData: BlurredCover.cached(coverKey),
      builder: (context, snap) {
        final cover = snap.data;
        return Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppColors.background),
            if (soft)
              _SoftPicture(cover: cover)
            else if (cover != null)
              _picture(cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x55000000),
                    Color(0x99000000),
                    Color(0xEE000000),
                  ],
                  stops: [0, 0.55, 1],
                ),
              ),
            ),
            const EggTint(),
          ],
        );
      },
    );
  }
}

class _SoftPicture extends StatefulWidget {
  const _SoftPicture({required this.cover});

  final BlurredCover? cover;

  @override
  State<_SoftPicture> createState() => _SoftPictureState();
}

class _SoftPictureState extends State<_SoftPicture>
    with SingleTickerProviderStateMixin {
  late final AnimationController _in;
  late final Animation<double> _out;
  BlurredCover? _old;

  @override
  void initState() {
    super.initState();
    _in = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      value: 1,
    )..addStatusListener(_onStatus);
    _out = ReverseAnimation(_in);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _old != null) {
      setState(() => _old = null);
    }
  }

  @override
  void didUpdateWidget(_SoftPicture old) {
    super.didUpdateWidget(old);
    if (old.cover == widget.cover) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    _old = old.cover;
    _in.forward(from: 0);
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final old = _old;
    final cover = widget.cover;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (old != null) _Backdrop._picture(old, cover == null ? _out : null),
        if (cover != null) _Backdrop._picture(cover, _in),
      ],
    );
  }
}

class _Grabber extends StatelessWidget {
  const _Grabber();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: Colors.white38,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _TitleRow extends StatelessWidget {
  const _TitleRow({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
    final fav = context.select<CollectionsController, bool>(
      (c) => c.isFavourite(song.id),
    );
    final quality = AudioQuality.label(
      uri: song.uri,
      format: song.format,
      sampleRate: song.sampleRate,
      bitrate: song.bitrate,
      bitDepth: song.bitDepth,
    );
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EggFont.title(
                  context,
                  const TextStyle(
                    color: Colors.white,
                    fontFamily: 'Inter',
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SongCredit(
                song,
                style: EggFont.apply(
                  context,
                  const TextStyle(
                    color: Colors.white70,
                    fontFamily: 'Inter',
                    fontSize: 15,
                  ),
                ),
              ),
              if (quality.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    quality,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EggFont.apply(
                      context,
                      const TextStyle(
                        color: Colors.white54,
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Transform.translate(
          offset: const Offset(20, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!song.borrowed)
                IconButton(
                  tooltip: fav ? context.l.unfavourite : context.l.favourite,
                  icon: EggFavoriteIcon(
                    on: fav,
                    fallback: Icon(
                      fav ? Icons.star_rounded : Icons.star_outline_rounded,
                      color: Colors.white,
                    ),
                  ),
                  onPressed: () => toggleFavouriteWithNotice(context, song),
                ),
              SongMenuButton(song: song),
            ],
          ),
        ),
      ],
    );
  }
}

class _CoverPanel extends StatelessWidget {
  const _CoverPanel({
    required this.song,
    this.steady = false,
    this.title = true,
    this.swiping,
  });

  final Song song;
  final bool steady;
  final bool title;
  final ValueNotifier<bool>? swiping;

  Widget _firstLook(double size, {required bool plain}) => Stack(
    fit: StackFit.expand,
    children: [
      FittedBox(
        child: CoverArt(
          coverKey: song.coverKey,
          size: PillCover.size,
          radius: 0,
        ),
      ),
      if (plain) CoverArt(coverKey: song.coverKey, size: size, radius: 0),
    ],
  );

  Widget _cover(BuildContext context, double size, {required bool flies}) {
    final pixels = EggFont.pixelsOf(context);
    final alone = swiping != null;
    return MorphCover(
      on: flies,
      child: EggCoverStickers(
        size: size,
        child: SnowLedge(
          radius: FramedCover.radius,
          child: MorphRound(
            on: flies,
            radius: FramedCover.radius,
            child: FramedCover(
              cover: CoverArt(
                key: alone ? ValueKey(song.coverKey) : null,
                coverKey: song.coverKey,
                size: size,
                radius: FramedCover.radius,
                pixels: pixels,
                smooth: EggFont.smoothOf(context),
                step: steady ? 256 : 1,
                under: alone ? _firstLook(size, plain: pixels != null) : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final swiping = this.swiping;
    final calling = EggPhone.of(context) != null;
    final stage = MorphReveal(
      on: calling,
      child: EggPhoneStage(
        child: LayoutBuilder(
          builder: (context, c) => Center(
            child: _cover(
              context,
              math.max(0, math.min(c.maxWidth, c.maxHeight - 16)),
              flies: !calling,
            ),
          ),
        ),
      ),
    );
    return Column(
      children: [
        Expanded(
          child: swiping == null
              ? stage
              : CoverSwipe(busy: swiping, pane: !title, child: stage),
        ),
        if (title)
          MorphReveal(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 16),
                _TitleRow(song: song),
                _SongNote(song: song),
              ],
            ),
          ),
      ],
    );
  }
}

class _SongNote extends StatelessWidget {
  const _SongNote({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
    final note = context.select<CollectionsController, String?>(
      (c) => c.noteOf(song.id),
    );
    if (note == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => editNote(context, song),
        child: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.edit_note_rounded,
                  color: Colors.white54,
                  size: 16,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  note,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PlayerSeekBar extends StatefulWidget {
  const PlayerSeekBar({super.key, this.times = true});

  final bool times;

  @override
  State<PlayerSeekBar> createState() => _PlayerSeekBarState();
}

class _PlayerSeekBarState extends State<PlayerSeekBar> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final (duration, mayLead) = context
        .select<PlayerController, (Duration, bool)>(
          (p) => (p.duration, p.mayLead),
        );
    if (!mayLead) _dragValue = null;
    final total = duration.inMilliseconds.toDouble();
    final style = EggFont.apply(
      context,
      const TextStyle(color: Colors.white70, fontFamily: 'Inter', fontSize: 11),
    );
    final pulse = EggPulse.of(context);

    return EggAccent(
      fallback: Colors.white,
      builder: (context, accent) => StreamBuilder<Duration>(
        stream: player.positionStream,
        initialData: player.position,
        builder: (context, snap) {
          final pos = snap.data ?? Duration.zero;
          final value =
              _dragValue ??
              (total <= 0
                  ? 0.0
                  : pos.inMilliseconds.clamp(0, total).toDouble());
          final shown = Duration(milliseconds: value.round());
          return Row(
            children: [
              if (widget.times)
                SizedBox(
                  width: 40,
                  child: Text(formatClock(shown), style: style),
                ),
              Expanded(
                child: _withPulse(
                  pulse,
                  progress: total <= 0 ? 0 : value / total,
                  at: pos,
                  child: SliderTheme(
                    data: _trackFor(
                      pulse,
                      SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: accent,
                        inactiveTrackColor: Colors.white24,
                        disabledActiveTrackColor: mayLead ? null : accent,
                        disabledInactiveTrackColor: mayLead
                            ? null
                            : Colors.white24,
                        thumbColor: accent,
                        overlayColor: Colors.white12,
                        thumbShape: EggThumb.shapeOf(
                          context,
                          RoundSliderThumbShape(
                            enabledThumbRadius: mayLead ? 6 : 0,
                          ),
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 14,
                        ),
                      ),
                    ),
                    child: Slider(
                      min: 0,
                      max: total <= 0 ? 1 : total,
                      value: total <= 0 ? 0 : value,
                      onChanged: total <= 0 || !mayLead
                          ? null
                          : (v) => setState(() => _dragValue = v),
                      onChangeEnd: (v) async {
                        await player.seek(Duration(milliseconds: v.round()));
                        if (mounted) setState(() => _dragValue = null);
                      },
                    ),
                  ),
                ),
              ),
              if (widget.times)
                SizedBox(
                  width: 40,
                  child: Text(
                    formatClock(duration),
                    style: style,
                    textAlign: TextAlign.right,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

SliderThemeData _trackFor(PulsePiece? pulse, SliderThemeData theme) =>
    pulse == null ? theme : EggPulse.track(theme);

Widget _withPulse(
  PulsePiece? pulse, {
  required double progress,
  required Duration at,
  required Widget child,
}) {
  if (pulse == null) return child;
  return Builder(
    builder: (context) => Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: EggPulse.inset,
              vertical: 6,
            ),
            child: EggPulseTrack(
              piece: pulse,
              progress: progress,
              at: at,
              still: MediaQuery.maybeDisableAnimationsOf(context) ?? false,
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

class _Controls extends StatelessWidget {
  const _Controls();

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final (playing, hasNext, mayLead) = context
        .select<PlayerController, (bool, bool, bool)>(
          (p) => (p.isPlaying, p.hasNext, p.mayLead),
        );
    final slots = sideSlots(context);
    return EggAccent(
      fallback: Colors.white,
      builder: (context, accent) => Row(
        children: [
          for (final button in <Widget>[
            IconButton(
              tooltip: slots.left.tip,
              icon: Icon(
                slots.left.icon,
                color: slots.left.on ? accent : Colors.white38,
              ),
              onPressed: slots.left.onTap,
            ),
            IconButton(
              tooltip: context.l.previous,
              iconSize: 40,
              color: Colors.white,
              disabledColor: Colors.white30,
              icon: const Icon(Icons.fast_rewind_rounded),
              onPressed: mayLead ? player.previous : null,
            ),
            IconButton(
              tooltip: playing ? context.l.pause : context.l.play,
              iconSize: 56,
              padding: EdgeInsets.zero,
              color: accent,
              icon: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              onPressed: player.togglePlay,
            ),
            IconButton(
              tooltip: context.l.next,
              iconSize: 40,
              color: Colors.white,
              disabledColor: Colors.white30,
              icon: const Icon(Icons.fast_forward_rounded),
              onPressed: hasNext ? player.next : null,
            ),
            IconButton(
              tooltip: slots.right.tip,
              icon: Icon(
                slots.right.icon,
                color: slots.right.on ? accent : Colors.white38,
              ),
              onPressed: slots.right.onTap,
            ),
          ])
            Expanded(child: Center(child: button)),
        ],
      ),
    );
  }
}

List<MenuAction> lyricOptions(
  BuildContext context,
  Lyrics lyrics,
  SettingsController settings,
) => [
  if (lyrics.hasTranslation)
    MenuAction(
      settings.lyricsTranslation
          ? context.l.hideTranslation
          : context.l.showTranslation,
      Icons.translate_rounded,
      () => settings.setLyricsTranslation(!settings.lyricsTranslation),
    ),
  if (lyrics.hasRomaji)
    MenuAction(
      settings.lyricsRomaji
          ? context.l.hideRomanization
          : context.l.showRomanization,
      Icons.abc_rounded,
      () => settings.setLyricsRomaji(!settings.lyricsRomaji),
    ),
  if (lyrics.translationKeys.length > 1)
    for (final key in lyrics.translationKeys)
      MenuAction(
        translationName(key, context.l),
        key ==
                lyrics.pickTranslation(
                  settings.lyricsTranslationLanguage,
                  context.l.localeName,
                )
            ? Icons.check_rounded
            : Icons.language_rounded,
        () => settings.setLyricsTranslationLanguage(key),
      ),
];

class _BottomRow extends StatelessWidget {
  const _BottomRow({
    required this.song,
    required this.lyricsOn,
    required this.onLyrics,
    this.queueOn = false,
    this.onQueue,
    this.gathered = 0,
  });

  static const slot = 52.0;

  final Song song;
  final bool lyricsOn;
  final VoidCallback onLyrics;
  final bool queueOn;
  final VoidCallback? onQueue;
  final double gathered;

  static Future<void> _translate(
    BuildContext context,
    Lyrics lyrics,
    SettingsController settings,
  ) async {
    final actions = lyricOptions(context, lyrics, settings);
    if (actions.length == 1) {
      await actions.single.onSelected();
      return;
    }
    final box = context.findRenderObject()! as RenderBox;
    await showContextMenu(
      context,
      box.localToGlobal(box.size.center(Offset.zero)),
      actions,
    );
  }

  Widget _translateButton(Lyrics lyrics) => Builder(
    builder: (context) {
      final settings = context.watch<SettingsController?>();
      final on =
          (lyrics.hasTranslation && (settings?.lyricsTranslation ?? true)) ||
          (lyrics.hasRomaji && (settings?.lyricsRomaji ?? false));
      return IconButton(
        tooltip: context.l.translation,
        icon: Icon(
          Icons.translate_rounded,
          color: on ? Colors.white : Colors.white70,
        ),
        onPressed: settings == null
            ? null
            : () => _translate(context, lyrics, settings),
      );
    },
  );

  Future<void> _output(BuildContext context) async {
    final notices = context.read<NoticeController>();
    final failed = context.l.outputPickerFailed;
    final result = await AudioOutput.showPicker();
    if (result == OutputPicker.none) {
      notices.show(failed, icon: Icons.headphones_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (open, staged) = context.select<PlayerController, (bool, bool)>(
      (p) => (p.sharing, p.onStage),
    );
    return FutureBuilder<Lyrics?>(
      future: lyricsOn ? context.read<LyricsService?>()?.load(song) : null,
      builder: (context, snap) {
        final lyrics = lyricsOn ? snap.data : null;
        final translatable =
            lyrics != null && (lyrics.hasTranslation || lyrics.hasRomaji);
        return _row(context, translatable ? lyrics : null, open, staged);
      },
    );
  }

  Widget _row(
    BuildContext context,
    Lyrics? translatable,
    bool open,
    bool staged,
  ) {
    final buttons = [
      IconButton(
        tooltip: context.l.lyrics,
        icon: Icon(
          Icons.lyrics_outlined,
          color: lyricsOn ? Colors.white : Colors.white70,
        ),
        onPressed: onLyrics,
      ),
      if (translatable != null) _translateButton(translatable),
      if (AudioOutput.supported)
        IconButton(
          tooltip: context.l.audioOutput,
          icon: const Icon(Icons.headphones_rounded, color: Colors.white70),
          onPressed: () => _output(context),
        ),
      IconButton(
        tooltip: context.l.queue,
        icon: Icon(
          Icons.queue_music_rounded,
          color: queueOn ? Colors.white : Colors.white70,
        ),
        onPressed: onQueue ?? () => showQueueSheet(context),
      ),
      if (!staged)
        IconButton(
          tooltip: context.l.room,
          icon: Icon(
            Icons.groups_rounded,
            color: open ? Colors.white : Colors.white70,
          ),
          onPressed: () => RoomPage.open(context),
        ),
    ];
    final row = Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: buttons,
    );
    if (gathered == 0) return row;
    return LayoutBuilder(
      builder: (context, c) => Align(
        alignment: Alignment.centerRight,
        heightFactor: 1,
        child: Container(
          width: lerpDouble(c.maxWidth, buttons.length * slot + 12, gathered),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12 * gathered),
            borderRadius: BorderRadius.circular(999),
          ),
          child: row,
        ),
      ),
    );
  }
}

class _YoruCaption extends StatelessWidget {
  const _YoruCaption({required this.lyricsOn});

  final bool lyricsOn;

  @override
  Widget build(BuildContext context) {
    final yoruOn = context.select<YoruController, bool>((y) => y.enabled);
    final playing = context.select<PlayerController, bool>((p) => p.isPlaying);
    if (!yoruOn) return const SizedBox(height: 8);
    final text = lyricsOn
        ? context.l.yoruKaraoke
        : (playing ? context.l.yoruListening : context.l.yoruPaused);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: fadeSwitch,
        child: Text(
          text,
          key: ValueKey(text),
          style: EggFont.apply(
            context,
            const TextStyle(
              color: Colors.white70,
              fontFamily: 'Inter',
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showQueueSheet(BuildContext context) => showGlassSheet<void>(
  context,
  builder: (context) => GlassPopup(
    sheet: true,
    flush: true,
    scroll: false,
    title: context.l.upNext,
    caption: QueueList.hint(context),
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.5,
      child: QueueList(
        heading: false,
        end: GlassPopup.listEnd,
        onPicked: () => Navigator.of(context).pop(),
      ),
    ),
  ),
);

class QueueList extends StatefulWidget {
  const QueueList({
    super.key,
    required this.onPicked,
    this.heading = true,
    this.end = 0,
    this.inset = 24,
    this.row,
    this.rows = 0,
  });

  final VoidCallback onPicked;
  final bool heading;
  final double end;
  final double inset;
  final double? row;
  final double rows;

  static String? hint(BuildContext context) =>
      context.read<PlayerController>().onStage
      ? null
      : Tip.onTouch
      ? context.l.queueHint
      : context.l.queueHintPointer;

  static double startAt(int index, int count, double row, double rows) =>
      math.max(0, math.min(index * row, (count - rows) * row));

  @override
  State<QueueList> createState() => _QueueListState();
}

class _QueueListState extends State<QueueList> {
  ScrollController? _scroll;

  static Widget _lift(Widget child, int index, Animation<double> animation) =>
      Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Positioned(
              left: 6,
              top: 0,
              right: 6,
              bottom: 0,
              child: FadeTransition(
                opacity: animation,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xF0303030),
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black54,
                        blurRadius: 16,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      );

  @override
  void initState() {
    super.initState();
    final row = widget.row;
    if (row == null) return;
    final player = context.read<PlayerController>();
    final queue = player.queue;
    final at = queue.indexWhere((s) => s == player.current);
    _scroll = ScrollController(
      initialScrollOffset: QueueList.startAt(
        at,
        queue.length,
        row,
        widget.rows,
      ),
    );
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final queue = player.queue;
        final current = player.current;
        final staged = player.onStage;
        final hint = QueueList.hint(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.heading) ...[
              Padding(
                padding: EdgeInsets.fromLTRB(widget.inset, 0, widget.inset, 2),
                child: Text(
                  context.l.upNext,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'Inter',
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(widget.inset, 0, widget.inset, 8),
                child: hint == null
                    ? null
                    : Text(
                        hint,
                        style: const TextStyle(
                          color: Colors.white38,
                          fontFamily: 'Inter',
                          fontSize: 12,
                        ),
                      ),
              ),
            ],
            Expanded(
              child: ScrollFade(
                child: ReorderableListView.builder(
                  scrollController: _scroll,
                  padding: EdgeInsets.only(bottom: widget.end),
                  proxyDecorator: _lift,
                  itemExtent: widget.row,
                  buildDefaultDragHandles: false,
                  itemCount: queue.length,
                  onReorderItem: player.moveItem,
                  itemBuilder: (context, i) {
                    final s = queue[i];
                    final active = s == current;
                    final tile = _QueueTile(
                      song: s,
                      index: i,
                      active: active,
                      fixed: staged,
                      inset: widget.inset,
                      onTap: staged && (active || !player.mayJump)
                          ? null
                          : () {
                              player.jumpTo(i);
                              widget.onPicked();
                            },
                    );
                    if (active || !player.mayRemove(s)) {
                      return KeyedSubtree(key: ValueKey(s.id), child: tile);
                    }
                    if (!Tip.onTouch) {
                      return MenuTarget(
                        key: ValueKey(s.id),
                        actions: (context) => [
                          if (!staged)
                            MenuAction(
                              context.l.playNext,
                              Icons.queue_play_next_rounded,
                              () => player.playNext([s]),
                            ),
                          MenuAction(
                            context.l.remove,
                            Icons.remove_circle_outline_rounded,
                            () => player.removeAt(player.queue.indexOf(s)),
                          ),
                        ],
                        child: tile,
                      );
                    }
                    return Dismissible(
                      key: ValueKey(s.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        color: Colors.white12,
                        child: const Icon(
                          Icons.remove_circle_outline_rounded,
                          color: Colors.white,
                        ),
                      ),
                      onDismissed: (_) => player.removeAt(i),
                      child: tile,
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _QueueTile extends StatelessWidget {
  const _QueueTile({
    required this.song,
    required this.index,
    required this.active,
    required this.fixed,
    required this.inset,
    required this.onTap,
  });

  final Song song;
  final int index;
  final bool active;
  final bool fixed;
  final double inset;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.only(left: inset, right: 16),
      leading: CoverArt(coverKey: song.coverKey, size: 44, radius: 8),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: 'Inter',
          fontWeight: active ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      subtitle: SongCredit(song),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (active) const Icon(Icons.graphic_eq_rounded, color: Colors.white),
          if (fixed)
            const SizedBox(width: 8)
          else
            ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.drag_handle_rounded, color: Colors.white54),
              ),
            ),
        ],
      ),
      onTap: onTap,
    );
  }
}

class PlayerLyrics extends StatelessWidget {
  const PlayerLyrics({
    super.key,
    required this.song,
    this.title = true,
    this.air = 0,
  });

  final Song song;
  final bool title;
  final double air;

  @override
  Widget build(BuildContext context) {
    final service = context.read<LyricsService>();
    return Column(
      children: [
        if (title) ...[_TitleRow(song: song), const SizedBox(height: 8)],
        Expanded(
          child: EggPhoneStage(
            child: FutureBuilder<Lyrics?>(
              key: ValueKey(song.id),
              future: service.load(song),
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const SizedBox.shrink();
                }
                final lyrics = snap.data;
                if (lyrics == null || lyrics.isEmpty) {
                  return _NoLyrics(borrowed: song.borrowed);
                }
                if (!lyrics.synced) return _PlainLyrics(text: lyrics.plain);
                return SyncedLyrics(lyrics: lyrics, air: air);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _NoLyrics extends StatelessWidget {
  const _NoLyrics({required this.borrowed});

  final bool borrowed;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Center(
      child: Text(
        borrowed ? l.noLyrics : '${l.noLyrics}\n${l.noLyricsHint}',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white54, fontFamily: 'Inter'),
      ),
    );
  }
}

class _PlainLyrics extends StatelessWidget {
  const _PlainLyrics({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return ScrollFade(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white70,
            fontFamily: 'Inter',
            fontSize: 20,
            fontWeight: FontWeight.w600,
            height: 1.5,
          ),
        ),
      ),
    );
  }
}

class SyncedLyrics extends StatefulWidget {
  const SyncedLyrics({super.key, required this.lyrics, this.air = 0});

  final Lyrics lyrics;
  final double air;

  double get anchor => lerpDouble(usualAnchor, WideCard.anchor, air)!;

  static const maxExtrapolation = Duration(seconds: 1);
  static const usualAnchor = 0.3;
  static const waveLine = Duration(milliseconds: 620);
  static const waveStagger = Duration(milliseconds: 45);
  static const waveReach = 8;

  static double waveDelay(int line, int current) =>
      (line - current + 1).clamp(0, waveReach) *
      waveStagger.inMilliseconds.toDouble();

  static double waveOffset(double shift, double elapsedMs, double delayMs) {
    final t = ((elapsedMs - delayMs) / waveLine.inMilliseconds).clamp(0.0, 1.0);
    return shift * (1 - Curves.easeOutCubic.transform(t));
  }

  @override
  State<SyncedLyrics> createState() => _SyncedLyricsState();
}

class _SyncedLyricsState extends State<SyncedLyrics>
    with TickerProviderStateMixin {
  late final List<GlobalKey> _keys = [
    for (var i = 0; i < widget.lyrics.lines.length; i++) GlobalKey(),
  ];
  final _introKey = GlobalKey();
  final _clock = ValueNotifier<Duration>(Duration.zero);
  late final PlayerController _player;
  late final Ticker _ticker;
  StreamSubscription<Duration>? _sub;
  Duration _base = Duration.zero;
  DateTime _baseAt = DateTime.now();
  int _current = -2;
  int _shown = -2;
  DateTime _userScrolledAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _browsing = false;
  Timer? _browseTimer;
  int? _hover;
  final _scroll = ScrollController();
  (double, double, double)? _fitted;
  double _shift = 0;
  int _waveAt = 0;
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration:
        SyncedLyrics.waveLine +
        SyncedLyrics.waveStagger * SyncedLyrics.waveReach,
  );

  double _waveMs() => _wave.value * _wave.duration!.inMilliseconds.toDouble();

  double _offsetOf(int line) => _wave.isAnimating
      ? SyncedLyrics.waveOffset(
          _shift,
          _waveMs(),
          SyncedLyrics.waveDelay(line, _waveAt),
        )
      : 0;

  @override
  void initState() {
    super.initState();
    _player = context.read<PlayerController>();
    _ticker = createTicker((_) => _apply(_extrapolated()));
    _setBase(_player.position);
    _sub = _player.positionStream.listen(_setBase);
    _player.addListener(_onPlayer);
    _onPlayer();
  }

  void _setBase(Duration p) {
    _base = p;
    _baseAt = DateTime.now();
    _apply(p);
  }

  Duration _extrapolated() {
    if (!_player.isPlaying) return _base;
    var ahead = DateTime.now().difference(_baseAt);
    if (ahead > SyncedLyrics.maxExtrapolation) {
      ahead = SyncedLyrics.maxExtrapolation;
    }
    return _base + ahead;
  }

  void _onPlayer() {
    if (_player.isPlaying && !_ticker.isActive) {
      _baseAt = DateTime.now();
      _ticker.start();
    } else if (!_player.isPlaying && _ticker.isActive) {
      _ticker.stop();
      _apply(_base);
    }
  }

  void _apply(Duration pos) {
    if (!mounted) return;
    _clock.value = pos;
    final index = widget.lyrics.indexAt(pos);
    if (index != _current) {
      setState(() => _current = index);
      _follow(index);
    }
  }

  void _follow(int index) {
    if (index == _shown) return;
    _shown = index;
    if (DateTime.now().difference(_userScrolledAt) <
        const Duration(seconds: 3)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = (index < 0 ? _introKey : _keys[index]).currentContext;
      if (ctx == null || !ctx.mounted || !_scroll.hasClients) return;
      final box = ctx.findRenderObject();
      if (box == null) return;
      final position = _scroll.position;
      final target = RenderAbstractViewport.of(box)
          .getOffsetToReveal(box, widget.anchor)
          .offset
          .clamp(position.minScrollExtent, position.maxScrollExtent);
      final delta = target - position.pixels;
      if (delta.abs() < 0.5) return;
      final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (still) {
        _scroll.jumpTo(target);
        return;
      }
      if (delta.abs() > position.viewportDimension * 0.6) {
        _wave.stop();
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      final left = _offsetOf(index);
      _scroll.jumpTo(target);
      _shift = delta + left;
      _waveAt = index;
      _wave.forward(from: 0);
    });
  }

  void _fit(double width, double room) {
    final fit = (width, room, widget.anchor);
    final before = _fitted;
    _fitted = fit;
    if (before == null || before == fit) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _fitted != fit || !_scroll.hasClients) return;
      if (DateTime.now().difference(_userScrolledAt) <
          const Duration(seconds: 3)) {
        return;
      }
      final ctx = (_current < 0 ? _introKey : _keys[_current]).currentContext;
      if (ctx == null || !ctx.mounted) return;
      final box = ctx.findRenderObject();
      if (box == null) return;
      final position = _scroll.position;
      final left = _offsetOf(_current);
      if (_wave.isAnimating) _wave.value = 1;
      _scroll.jumpTo(
        (RenderAbstractViewport.of(
                  box,
                ).getOffsetToReveal(box, widget.anchor).offset -
                left)
            .clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    });
  }

  @override
  void dispose() {
    _player.removeListener(_onPlayer);
    _sub?.cancel();
    _ticker.dispose();
    _clock.dispose();
    _browseTimer?.cancel();
    _wave.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Duration _lineEnd(int i) {
    final lines = widget.lyrics.lines;
    final start = lines[i].time;
    final next = i + 1 < lines.length ? lines[i + 1].time : null;
    final cap = start + const Duration(seconds: 8);
    if (next == null || next > cap) return cap;
    return next;
  }

  @override
  Widget build(BuildContext context) {
    final mayLead = context.select<PlayerController, bool>((p) => p.mayLead);
    final lines = widget.lyrics.lines;
    final current = _current;
    final lookAt = eggLyricStyleAt(context);
    final air = widget.air;
    final roomy = lyricRoom(context, air);
    final (showTranslation, showRomaji, chosen) = context
        .select<SettingsController?, (bool, bool, String?)>(
          (s) => (
            s?.lyricsTranslation ?? true,
            s?.lyricsRomaji ?? false,
            s?.lyricsTranslationLanguage,
          ),
        );
    final translationKey =
        widget.lyrics.pickTranslation(chosen, context.l.localeName) ??
        Lyrics.fileTranslation;

    return NotificationListener<UserScrollNotification>(
      onNotification: (_) {
        _userScrolledAt = DateTime.now();
        if (!_browsing) setState(() => _browsing = true);
        _browseTimer?.cancel();
        _browseTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _browsing = false);
        });
        return false;
      },
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: LayoutBuilder(
          builder: (context, box) {
            _fit(box.maxWidth, roomy);
            return LyricBleed(
              child: ShaderMask(
                shaderCallback: (rect) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: const [
                    Colors.transparent,
                    Colors.white,
                    Colors.white,
                    Colors.transparent,
                  ],
                  stops: [
                    0,
                    lerpDouble(0.08, 0.14, air)!,
                    lerpDouble(0.88, 0.8, air)!,
                    1,
                  ],
                ).createShader(rect),
                blendMode: BlendMode.dstIn,
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(
                    LyricFocus.bleed,
                    box.hasBoundedHeight
                        ? lerpDouble(
                            40,
                            math.max(40, box.maxHeight * widget.anchor),
                            air,
                          )!
                        : 40,
                    LyricFocus.bleed,
                    box.hasBoundedHeight
                        ? math.max(40, box.maxHeight * (1 - widget.anchor))
                        : 40,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (lines.first.time > Duration.zero &&
                          !lines.first.isGap)
                        _waving(
                          -1,
                          _Dots(
                            key: _introKey,
                            active: current < 0,
                            look: lookAt(Duration.zero),
                            clock: _clock,
                          ),
                        ),
                      for (final (i, line) in lines.indexed)
                        _waving(
                          i,
                          MouseRegion(
                            cursor: mayLead
                                ? SystemMouseCursors.click
                                : MouseCursor.defer,
                            onEnter: (_) => setState(() => _hover = i),
                            onExit: (_) {
                              if (_hover == i) setState(() => _hover = null);
                            },
                            child: GestureDetector(
                              key: _keys[i],
                              behavior: HitTestBehavior.opaque,
                              onTap: mayLead
                                  ? () => _player.seek(line.time)
                                  : null,
                              child: LyricFocus(
                                air: air,
                                distance: _browsing || _hover == i
                                    ? 0
                                    : i - math.max(current, -1),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    vertical: lyricGap(roomy, air),
                                  ),
                                  child: line.isGap
                                      ? _Dots(
                                          active: i == current,
                                          look: lookAt(line.time),
                                          clock: _clock,
                                        )
                                      : LyricLineView(
                                          air: air,
                                          line: EggLyricFx.lineOf(
                                            lookAt(line.time),
                                            line,
                                          ),
                                          look: lookAt(line.time),
                                          showTranslation: showTranslation,
                                          translationKey: translationKey,
                                          showRomaji: showRomaji,
                                          state: i == current
                                              ? LineState.current
                                              : (i < current
                                                    ? LineState.past
                                                    : LineState.future),
                                          clock: _clock,
                                          end: EggLyricFx.endOf(
                                            lookAt(line.time),
                                            line,
                                            _lineEnd(i),
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _waving(int line, Widget child) => AnimatedBuilder(
    animation: _wave,
    child: child,
    builder: (context, child) =>
        Transform.translate(offset: Offset(0, _offsetOf(line)), child: child),
  );
}

enum LineState { past, current, future }

class LyricBleed extends SingleChildRenderObjectWidget {
  const LyricBleed({super.key, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLyricBleed();
}

class _RenderLyricBleed extends RenderShiftedBox {
  _RenderLyricBleed() : super(null);

  static const _b = LyricFocus.bleed;

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    final c = constraints;
    child.layout(
      c.hasBoundedWidth
          ? c.copyWith(
              minWidth: c.minWidth + 2 * _b,
              maxWidth: c.maxWidth + 2 * _b,
            )
          : c,
      parentUsesSize: true,
    );
    size = c.constrain(Size(child.size.width - 2 * _b, child.size.height));
    (child.parentData! as BoxParentData).offset = const Offset(-_b, 0);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    final offset = (child.parentData! as BoxParentData).offset;
    return result.addWithPaintOffset(
      offset: offset,
      position: position,
      hitTest: (result, p) => child.hitTest(result, position: p),
    );
  }
}

class LyricFocus extends StatelessWidget {
  const LyricFocus({
    super.key,
    required this.distance,
    this.air = 0,
    required this.child,
  });

  final int distance;
  final double air;
  final Widget child;

  static const reach = 5;
  static const maxSigma = 4.0;
  static const bleed = 14.0;
  static const duration = Duration(milliseconds: 520);

  static double sigmaFor(int d) {
    if (d == 0) return 0;
    final n = d.abs().clamp(0, reach);
    return d > 0 ? n * 0.8 : 1.2 + n * 0.9;
  }

  static double opacityFor(int d, [double air = 0]) {
    final usual = d >= 0
        ? 1 - (d.clamp(0, reach) * 0.08)
        : switch (d) {
            -1 => 0.55,
            -2 => 0.25,
            _ => 0.0,
          };
    if (air == 0) return usual;
    final few = switch (d) {
      0 => 1.0,
      1 => 0.85,
      2 => 0.6,
      3 => 0.32,
      4 => 0.1,
      -1 => 0.35,
      -2 => 0.08,
      _ => 0.0,
    };
    return lerpDouble(usual, few, air)!;
  }

  static double liftFor(int d) => d < 0 ? -10.0 * d.abs().clamp(0, 3) : 0;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: distance.toDouble()),
      duration: still ? Duration.zero : duration,
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, d, child) {
        final lo = d.floor(), t = d - lo;
        double mix(double Function(int) f) => f(lo) + (f(lo + 1) - f(lo)) * t;
        final sigma = math.min(mix(sigmaFor), maxSigma);
        final opacity = mix((d) => opacityFor(d, air)).clamp(0.0, 1.0);
        Widget out = Transform.translate(
          offset: Offset(0, mix(liftFor)),
          child: Opacity(opacity: opacity, child: child),
        );
        if (sigma > 0.05 && opacity > 0.01) {
          out = ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: out,
          );
        }
        return out;
      },
    );
  }
}

enum WordLayer { all, outline, fill, ghost }

const _lyricStyle = TextStyle(
  fontFamily: 'Inter',
  fontSize: 26,
  fontWeight: FontWeight.w800,
  height: 1.25,
  color: Colors.white,
);

const _lyricExtraStyle = TextStyle(
  fontFamily: 'Inter',
  fontSize: 16,
  fontWeight: FontWeight.w600,
  height: 1.3,
  color: Colors.white70,
);

const _lyricRomajiStyle = TextStyle(
  fontFamily: 'Inter',
  fontSize: 15,
  fontWeight: FontWeight.w600,
  fontStyle: FontStyle.italic,
  height: 1.3,
  color: Colors.white60,
);

const _lyricTranslationStyle = TextStyle(
  fontFamily: 'Inter',
  fontSize: 15,
  fontWeight: FontWeight.w500,
  height: 1.3,
  color: Colors.white70,
);

double lyricRoom(BuildContext context, double air) {
  final size = _lyricStyle.fontSize!;
  final scale = MediaQuery.textScalerOf(context).scale(size) / size;
  return lerpDouble(1, math.max(1, scale), air)!;
}

double lyricGap(double room, double air) => room * lerpDouble(8, 12.5, air)!;

class LyricLineView extends StatelessWidget {
  const LyricLineView({
    super.key,
    required this.line,
    required this.state,
    required this.clock,
    required this.end,
    this.air = 0,
    this.look,
    this.showTranslation = true,
    this.translationKey = Lyrics.fileTranslation,
    this.showRomaji = false,
  });

  static const currentScale = 1.0;
  static const restScale = 0.92;
  static const chatWidth = 0.82;

  final double air;
  final LyricLine line;
  final LineState state;
  final ValueListenable<Duration> clock;
  final Duration end;
  final LyricStylePiece? look;
  final bool showTranslation;
  final String translationKey;
  final bool showRomaji;

  @override
  Widget build(BuildContext context) {
    final current = state == LineState.current;
    final duet = EggLyricFx.duetOf(look, line);
    final duetLook = duet ? look?.duet : null;
    if (state == LineState.future) {
      SnowLedge.warm(
        context,
        line.words.map((w) => w.text),
        LyricWordView.styleOf(look, duet: duet),
      );
    }
    final Widget content = current && line.words.isNotEmpty
        ? RepaintBoundary(
            child: ValueListenableBuilder<Duration>(
              valueListenable: clock,
              builder: (context, raw, _) {
                final pos = EggLyricFx.stopFrame(look, raw);
                final layered = EggLyricFx.layered(look);
                final ghost = EggLyricFx.ghostLevel(look, line.text);
                final mood = EggLyricFx.moodOf(look, line.text);
                final rough = ghost > 1;
                final layers = [
                  if (ghost > 0)
                    for (var k = 0; k < 2; k++)
                      Transform.translate(
                        offset: EggLyricFx.ghostOffset(
                          pos,
                          k,
                          strong: ghost > 1,
                        ),
                        child: _words(
                          pos,
                          WordLayer.ghost,
                          ghost: k,
                          rough: rough,
                          duet: duet,
                        ),
                      ),
                  if (layered)
                    _words(
                      pos,
                      WordLayer.outline,
                      mood: mood,
                      rough: rough,
                      duet: duet,
                    ),
                  _words(
                    pos,
                    layered ? WordLayer.fill : WordLayer.all,
                    mood: mood,
                    rough: rough,
                    duet: duet,
                  ),
                ];
                return layers.length == 1
                    ? layers.single
                    : Stack(children: layers);
              },
            ),
          )
        : Text(
            line.text,
            textAlign: duet ? TextAlign.right : null,
            style: EggLyrics.style(_lyricStyle, look).copyWith(
              color: duetLook?.lit ?? EggLyrics.lit(look, Colors.white),
              fontStyle: duetLook?.italic == true ? FontStyle.italic : null,
            ),
          );
    final romaji = showRomaji ? line.romaji : null;
    final translation = showTranslation
        ? line.translationIn(translationKey)
        : null;
    final under = EdgeInsets.only(top: 4 * lyricRoom(context, air));
    final Widget body =
        line.extra.isEmpty && romaji == null && translation == null
        ? content
        : Column(
            crossAxisAlignment: duet
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              content,
              if (romaji != null)
                Padding(
                  padding: under,
                  child: Text(
                    romaji,
                    style: EggFont.withLook(_lyricRomajiStyle, look),
                  ),
                ),
              if (translation != null)
                Padding(
                  padding: under,
                  child: Text(
                    translation,
                    style: EggFont.withLook(_lyricTranslationStyle, look),
                  ),
                ),
              for (final e in line.extra)
                Padding(
                  padding: under,
                  child: Text(
                    e,
                    style: EggFont.withLook(_lyricExtraStyle, look),
                  ),
                ),
            ],
          );

    final side = EggLyricFx.chatSide(look, line);
    final chat = look?.chat;
    final Widget shown = side == null || chat == null
        ? (duet ? Align(alignment: Alignment.centerRight, child: body) : body)
        : LayoutBuilder(
            builder: (context, c) => Align(
              alignment: side == ChatSide.right
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: c.maxWidth * chatWidth),
                child: EggChatBubble(
                  side: side,
                  color: side == ChatSide.right ? chat.right : chat.left,
                  child: body,
                ),
              ),
            ),
          );

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      opacity: switch (state) {
        LineState.current => 1,
        LineState.past => 0.35,
        LineState.future => 0.55,
      },
      child: AnimatedScale(
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        alignment: side == ChatSide.right || duet
            ? Alignment.centerRight
            : Alignment.centerLeft,
        scale: current ? currentScale : restScale,
        child: shown,
      ),
    );
  }

  Widget _words(
    Duration pos,
    WordLayer layer, {
    int ghost = 0,
    LineMood mood = LineMood.normal,
    bool rough = false,
    bool duet = false,
  }) => Wrap(
    alignment: duet ? WrapAlignment.end : WrapAlignment.start,
    children: [
      for (final group in wordGroups(line.words))
        _settle(
          pos,
          layer,
          group,
          rough: rough,
          duet: duet,
          child: group.length == 1
              ? _word(
                  pos,
                  layer,
                  group.single,
                  ghost: ghost,
                  mood: mood,
                  rough: rough,
                  duet: duet,
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final i in group)
                      _word(
                        pos,
                        layer,
                        i,
                        ghost: ghost,
                        mood: mood,
                        rough: rough,
                        duet: duet,
                      ),
                  ],
                ),
        ),
    ],
  );

  Widget _settle(
    Duration pos,
    WordLayer layer,
    List<int> group, {
    required bool rough,
    required bool duet,
    required Widget child,
  }) {
    if (layer != WordLayer.all && layer != WordLayer.fill) return child;
    return SnowLedge.word(
      style: LyricWordView.styleOf(look, duet: duet),
      words: () => [
        for (final i in group)
          SnowWord(
            line.words[i].text,
            progress: _progressOf(pos, i),
            shift: EggLyrics.wordOffset(
              look,
              index: i,
              progress: _progressOf(pos, i),
              clock: pos,
              lift: LyricWordView.lift,
              since: _since(pos, i),
              drop: EggLyricFx.dropOf(look, line.words, i),
              hype: EggLyricFx.hypeOf(look, line.text),
              rough: rough,
            ).dy,
          ),
      ],
      child: child,
    );
  }

  double _since(Duration pos, int i) =>
      (pos - line.words[i].time).inMicroseconds /
      Duration.microsecondsPerSecond;

  double _progressOf(Duration pos, int i) => _progress(
    pos,
    line.words[i].time,
    i + 1 < line.words.length ? line.words[i + 1].time : end,
  );

  static final _latinEnd = RegExp(r"[A-Za-z0-9'\u2019]$");
  static final _latinStart = RegExp(r"^[A-Za-z0-9'\u2019]");

  static List<List<int>> wordGroups(List<LyricWord> words) {
    final groups = <List<int>>[];
    for (var i = 0; i < words.length; i++) {
      final joins =
          i > 0 &&
          _latinEnd.hasMatch(words[i - 1].text) &&
          _latinStart.hasMatch(words[i].text);
      if (joins) {
        groups.last.add(i);
      } else {
        groups.add([i]);
      }
    }
    return groups;
  }

  Widget _word(
    Duration pos,
    WordLayer layer,
    int i, {
    required int ghost,
    required LineMood mood,
    bool rough = false,
    bool duet = false,
  }) {
    final w = line.words[i];
    final hype = EggLyricFx.hypeOf(look, line.text);
    return LyricWordView(
      rough: rough,
      duet: duet,
      fading: EggLyricFx.fades(look, line.words, i),
      text: w.text,
      index: i,
      clock: pos,
      look: look,
      layer: layer,
      ghost: ghost,
      mood: mood,
      word: EggLyricFx.keyOf(line.words, i),
      hot: EggLyricFx.isHot(look, line.words, i),
      spin: EggLyricFx.spins(look, line.words, i),
      drop: EggLyricFx.dropOf(look, line.words, i),
      hype: hype,
      neon: EggLyricFx.isNeon(look, line.words, i),
      since: _since(pos, i),
      sparks: layer == WordLayer.outline || layer == WordLayer.ghost
          ? SparkKind.none
          : EggLyricFx.sparkKind(look, line.words, i, hype: hype),
      seed: line.time.inMilliseconds + i,
      progress: _progressOf(pos, i),
    );
  }

  static double _progress(Duration pos, Duration start, Duration end) {
    final span = (end - start).inMicroseconds;
    if (span <= 0) return pos >= start ? 1 : 0;
    return ((pos - start).inMicroseconds / span).clamp(0.0, 1.0);
  }
}

class LyricWordView extends StatelessWidget {
  const LyricWordView({
    super.key,
    required this.text,
    required this.progress,
    this.index = 0,
    this.clock = Duration.zero,
    this.look,
    this.layer = WordLayer.all,
    this.since = 0,
    this.sparks = SparkKind.none,
    this.seed = 0,
    this.hot = false,
    this.ghost = 0,
    this.mood = LineMood.normal,
    this.word,
    this.spin = false,
    this.drop = 0,
    this.hype = false,
    this.neon = false,
    this.rough = false,
    this.duet = false,
    this.fading = false,
  });

  static const lift = 3.0;
  static const softEdge = 0.18;

  static TextStyle styleOf(LyricStylePiece? look, {bool duet = false}) {
    final styled = EggLyrics.style(_lyricStyle, look);
    return duet && look?.duet?.italic == true
        ? styled.copyWith(fontStyle: FontStyle.italic)
        : styled;
  }

  final String text;
  final double progress;
  final int index;
  final Duration clock;
  final LyricStylePiece? look;
  final WordLayer layer;
  final double since;
  final SparkKind sparks;
  final int seed;
  final bool hot;
  final int ghost;
  final LineMood mood;
  final String? word;
  final bool spin;
  final int drop;
  final bool hype;
  final bool neon;
  final bool rough;
  final bool duet;
  final bool fading;

  Widget _glowing(TextStyle base, double p) {
    final glow = math.sin(math.pi * p);
    final look = this.look;
    final neonColor = neon ? look?.neonColor : null;
    final duetLit = duet ? look?.duet?.lit : null;
    final litColor =
        neonColor ??
        (hot && look?.hotColor != null
            ? look!.hotColor!
            : duetLit ?? EggLyrics.lit(look, Colors.white));
    return Text(
      text,
      style: base.copyWith(
        color: litColor,
        shadows: neonColor != null
            ? EggLyricFx.neonGlow(neonColor)
            : glow > 0.02
            ? [
                ...?base.shadows,
                Shadow(
                  color: litColor.withValues(alpha: 0.55 * glow),
                  blurRadius: 16 * glow,
                ),
              ]
            : base.shadows,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final look = this.look;
    final base = styleOf(look, duet: duet);
    final ghostColors = look?.ghost?.colors ?? const [];
    if (layer == WordLayer.ghost && ghostColors.isNotEmpty) {
      final color = ghostColors[ghost % ghostColors.length];
      return Transform.translate(
        offset: EggLyrics.wordOffset(
          look,
          index: index,
          progress: p,
          clock: clock,
          lift: lift,
          since: since,
          hot: hot,
          drop: drop,
          hype: hype,
          rough: rough,
        ),
        child: Transform(
          transform: EggLyrics.wordTransform(
            look,
            progress: p,
            since: since,
            index: index,
            clock: clock,
            spin: spin,
            hype: hype,
            rough: rough,
          ),
          alignment: Alignment.bottomCenter,
          child: Text(
            text,
            style: base.copyWith(
              color: color.withValues(alpha: p > 0 ? 0.55 : 0.16),
            ),
          ),
        ),
      );
    }
    final dimmed = Text(
      text,
      style: base.copyWith(
        color: layer == WordLayer.outline
            ? Colors.transparent
            : neon && look?.neonColor != null
            ? look!.neonColor!.withValues(alpha: 0.3)
            : duet && look?.duet?.dim != null
            ? look!.duet!.dim!
            : EggLyrics.dim(look, Colors.white38),
      ),
    );
    final lit = switch (layer) {
      WordLayer.outline when look != null => Text(
        text,
        style: EggLyricFx.outlineStyle(base, look, mood: mood),
      ),
      WordLayer.fill when look != null => Text(
        text,
        style: neon && look.neonColor != null
            ? EggLyricFx.neonStyle(base, look)
            : hot && look.hotColor != null
            ? EggLyricFx.hotStyle(base, look)
            : EggLyricFx.fillStyle(base, look, mood: mood),
      ),
      _ => _glowing(base, p),
    };

    final Widget body;
    if (p <= 0) {
      body = dimmed;
    } else if (p >= 1) {
      body = lit;
    } else {
      final from = (p - softEdge / 2).clamp(0.0, 1.0);
      final to = (p + softEdge / 2).clamp(0.0, 1.0);
      body = Stack(
        children: [
          dimmed,
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              colors: const [
                Colors.white,
                Colors.white,
                Colors.transparent,
                Colors.transparent,
              ],
              stops: [0, from, to, 1],
            ).createShader(rect),
            child: lit,
          ),
        ],
      );
    }

    final faded = fading && p > 0
        ? Opacity(opacity: EggLyricFx.fadeAt(since), child: body)
        : body;
    final spread = look?.motion == LyricMotion.recall
        ? EggLyricFx.recallAt(p > 0 ? since : -1) * EggLyricFx.recallSpread
        : 0.0;
    final Widget shown = spread < 0.05
        ? faded
        : Stack(
            clipBehavior: Clip.none,
            children: [
              Transform.translate(
                offset: Offset(-spread, spread * 0.3),
                child: Opacity(opacity: 0.28, child: faded),
              ),
              Transform.translate(
                offset: Offset(spread * 0.8, -spread * 0.4),
                child: Opacity(opacity: 0.28, child: faded),
              ),
              faded,
            ],
          );
    final moved = Transform.translate(
      offset: EggLyrics.wordOffset(
        look,
        index: index,
        progress: p,
        clock: clock,
        lift: lift,
        since: since,
        hot: hot,
        drop: drop,
        hype: hype,
        rough: rough,
      ),
      child: Transform(
        transform: EggLyrics.wordTransform(
          look,
          progress: p,
          since: since,
          index: index,
          clock: clock,
          spin: spin,
          hype: hype,
          rough: rough,
        ),
        alignment: Alignment.bottomCenter,
        child: look?.motion == LyricMotion.flicker || neon
            ? Opacity(opacity: EggLyricFx.flicker(since), child: shown)
            : shown,
      ),
    );
    if (look == null || sparks == SparkKind.none) return moved;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        moved,
        if (since >= 0 && since <= EggLyricFx.spanOf(look.sparks, sparks))
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: EggSparksPainter(
                  look: look,
                  kind: sparks,
                  since: since,
                  seed: seed,
                  word: word,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({super.key, required this.active, this.look, this.clock});

  final bool active;
  final LyricStylePiece? look;
  final ValueListenable<Duration>? clock;

  @override
  Widget build(BuildContext context) {
    final look = this.look;
    if (look != null && look.gapShape != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: RepaintBoundary(
          child: EggGapDots(look: look, active: active, clock: clock),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        '• • •',
        style: TextStyle(
          color: active ? Colors.white : Colors.white38,
          fontFamily: 'Inter',
          fontSize: active ? 24 : 18,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

String translationName(String key, AppLocalizations l) {
  if (key == Lyrics.fileTranslation) return l.translationFromFile;
  for (final language in Language.all) {
    if (Lyrics.languageTags(language.code).first == key) return language.name;
  }
  return key.toUpperCase();
}
