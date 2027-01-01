import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';

import '../app/motion.dart';
import '../app/scroll_behavior.dart';
import '../app/theme.dart';
import '../easter_eggs/ambient/snow_ledge.dart';
import '../easter_eggs/app_tint.dart';
import '../easter_eggs/easter_egg_layer.dart';
import '../easter_eggs/phone.dart';
import '../easter_eggs/player_effects.dart';
import '../easter_eggs/stickers.dart';
import '../l10n/l10n.dart';
import '../models/lyrics.dart';
import '../models/song.dart';
import '../pages/music_player.dart';
import '../providers/collections_controller.dart';
import '../providers/player_controller.dart';
import '../providers/settings_controller.dart';
import '../services/lyrics/lyrics_service.dart';
import '../widgets/app_glass.dart';
import '../widgets/context_menu.dart';
import '../widgets/cover_art.dart';
import '../widgets/menu_actions.dart';
import '../widgets/side_slots.dart';
import '../widgets/song_credit.dart';
import 'window_frame.dart';
import 'window_hub.dart';

enum PlayerModel { panel, small, long }

class PlayerWindowApp extends StatelessWidget {
  const PlayerWindowApp({super.key, required this.view});

  final int view;

  @override
  Widget build(BuildContext context) {
    final chosen = Language.localeFor(
      context.select<SettingsController?, String>(
        (s) => s?.language ?? Language.system,
      ),
    );
    return MaterialApp(
      title: 'ForYou Music Player',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const ForYouScrollBehavior(),
      locale: chosen,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      localeListResolutionCallback: (device, _) =>
          Language.resolve(chosen, device),
      builder: (context, child) => WindowFrame(
        view: view,
        child: EggAppTint(child: EasterEggLayer(child: child!)),
      ),
      theme: buildAppTheme(),
      home: PlayerWindow(view: view),
    );
  }
}

class PlayerWindow extends StatefulWidget {
  const PlayerWindow({super.key, required this.view});

  static const longRatio = 1.7;
  static const shortHeight = 260.0;
  static const shortRatio = 1.25;
  static const smallWidth = 300.0;
  static const smallHeight = 360.0;
  static const fade = Duration(milliseconds: 180);

  final int view;

  static PlayerModel modelFor(Size size) {
    final w = size.width;
    final h = size.height;
    if (w >= h * longRatio || (h < shortHeight && w >= h * shortRatio)) {
      return PlayerModel.long;
    }
    if (w < smallWidth || h < smallHeight) return PlayerModel.small;
    return PlayerModel.panel;
  }

  @override
  State<PlayerWindow> createState() => _PlayerWindowState();
}

class _PlayerWindowState extends State<PlayerWindow> {
  bool _hover = false;
  Size? _size;

  void _remember(Size size) {
    if (size == _size) return;
    _size = size;
    context.read<WindowHub?>()?.rememberPlayerSize(size);
  }

  Future<void> _menu(Offset at) async {
    final hub = context.read<WindowHub?>();
    if (hub == null) return;
    final l = context.l;
    await showContextMenu(context, at, [
      MenuAction(
        l.playerOnTopTitle,
        hub.onTop ? Icons.check_rounded : Icons.push_pin_outlined,
        () => hub.setOnTop(!hub.onTop),
      ),
      MenuAction(l.dockPlayer, Icons.view_sidebar_outlined, hub.dock),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    _remember(size);
    final model = PlayerWindow.modelFor(size);
    final song = context
        .select<PlayerController, (Song?, int)>((p) => (p.current, p.revision))
        .$1;
    final hub = context.watch<WindowHub?>();
    final closeLeft = hub?.layout.closeOnLeft ?? false;
    final body = song == null
        ? Center(
            child: Text(
              context.l.nothingPlaying,
              style: const TextStyle(
                color: Colors.white38,
                fontFamily: 'Inter',
              ),
            ),
          )
        : switch (model) {
            PlayerModel.panel => PanelModel(song: song),
            PlayerModel.small => SmallModel(song: song, hover: _hover),
            PlayerModel.long => LongModel(song: song),
          };
    return Material(
      color: AppColors.background,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onSecondaryTapUp: (d) => _menu(d.globalPosition),
          child: Stack(
            children: [
              Positioned.fill(
                child: WindowDragArea(
                  view: widget.view,
                  systemMenu: false,
                  child: KeyedSubtree(
                    key: ValueKey((model, song == null)),
                    child: EggStickerStage(coverShown: true, child: body),
                  ),
                ),
              ),
              if (hub != null && hub.customFrame)
                Positioned(
                  top: 8,
                  left: closeLeft ? 0 : null,
                  right: closeLeft ? null : 0,
                  child: IgnorePointer(
                    ignoring: !_hover,
                    child: AnimatedOpacity(
                      duration: PlayerWindow.fade,
                      opacity: _hover ? 1 : 0,
                      child: WindowButtons(
                        view: widget.view,
                        buttons: const [WindowButton.close],
                        onClose: hub.dock,
                      ),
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

class Transport extends StatelessWidget {
  const Transport({super.key, this.size = 40, this.extras = false});

  static const widthRatio = 3.9;

  final double size;
  final bool extras;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final (playing, hasNext, mayLead) = context
        .select<PlayerController, (bool, bool, bool)>(
          (p) => (p.isPlaying, p.hasNext, p.mayLead),
        );
    final slots = sideSlots(context);
    final l = context.l;
    final side = size * 0.72;
    final box = BoxConstraints.tightFor(width: size * 1.3, height: size * 1.1);
    final tight = IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return EggAccent(
      fallback: Colors.white,
      builder: (context, accent) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (extras)
              IconButton(
                tooltip: slots.left.tip,
                iconSize: size * 0.6,
                padding: EdgeInsets.zero,
                constraints: box,
                style: tight,
                icon: Icon(
                  slots.left.icon,
                  color: slots.left.on ? accent : Colors.white38,
                ),
                onPressed: slots.left.onTap,
              ),
            IconButton(
              tooltip: l.previous,
              iconSize: side,
              padding: EdgeInsets.zero,
              constraints: box,
              style: tight,
              color: Colors.white,
              disabledColor: Colors.white30,
              icon: const Icon(Icons.fast_rewind_rounded),
              onPressed: mayLead ? player.previous : null,
            ),
            IconButton(
              tooltip: playing ? l.pause : l.play,
              iconSize: size,
              padding: EdgeInsets.zero,
              constraints: box,
              style: tight,
              color: accent,
              icon: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              onPressed: player.togglePlay,
            ),
            IconButton(
              tooltip: l.next,
              iconSize: side,
              padding: EdgeInsets.zero,
              constraints: box,
              style: tight,
              color: Colors.white,
              disabledColor: Colors.white30,
              icon: const Icon(Icons.fast_forward_rounded),
              onPressed: hasNext ? player.next : null,
            ),
            if (extras)
              IconButton(
                tooltip: slots.right.tip,
                iconSize: size * 0.6,
                padding: EdgeInsets.zero,
                constraints: box,
                style: tight,
                icon: Icon(
                  slots.right.icon,
                  color: slots.right.on ? accent : Colors.white38,
                ),
                onPressed: slots.right.onTap,
              ),
          ],
        ),
      ),
    );
  }
}

class SongTitle extends StatelessWidget {
  const SongTitle({super.key, required this.song, this.size = 16});

  final Song song;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          song.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: EggFont.title(
            context,
            TextStyle(
              color: Colors.white,
              fontFamily: 'Inter',
              fontSize: size,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        SongCredit(
          song,
          style: EggFont.apply(
            context,
            TextStyle(
              color: Colors.white60,
              fontFamily: 'Inter',
              fontSize: size * 0.8,
            ),
          ),
        ),
      ],
    );
  }
}

class SongButtons extends StatelessWidget {
  const SongButtons({super.key, required this.song, this.size = 24});

  final Song song;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fav = context.select<CollectionsController, bool>(
      (c) => c.isFavourite(song.id),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!song.borrowed)
          IconButton(
            tooltip: fav ? context.l.unfavourite : context.l.favourite,
            iconSize: size,
            icon: EggFavoriteIcon(
              on: fav,
              fallback: Icon(
                fav ? Icons.star_rounded : Icons.star_outline_rounded,
                color: Colors.white,
              ),
            ),
            onPressed: () => toggleFavouriteWithNotice(context, song),
          ),
        SongMenuButton(song: song, size: size),
      ],
    );
  }
}

class WindowCover extends StatelessWidget {
  const WindowCover({
    super.key,
    required this.coverKey,
    required this.size,
    required this.radius,
  });

  final String coverKey;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: EggPhoneStage(
        child: EggCoverStickers(
          size: size,
          child: SnowLedge(
            radius: radius,
            child: CoverArt(
              coverKey: coverKey,
              size: size,
              radius: radius,
              pixels: EggFont.pixelsOf(context),
              smooth: EggFont.smoothOf(context),
            ),
          ),
        ),
      ),
    );
  }
}

double bounded(double value, double low, double high) =>
    value.clamp(low, high).toDouble();

class ScaledLyrics extends StatelessWidget {
  const ScaledLyrics({
    super.key,
    required this.song,
    required this.scale,
    this.air = 0,
  });

  final Song song;
  final double scale;
  final double air;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale)),
      child: PlayerLyrics(song: song, title: false, air: air),
    );
  }
}

class WideLayout extends StatelessWidget {
  const WideLayout({super.key, required this.song, required this.size});

  static const top = 32.0;
  static const extrasFrom = 230.0;
  static const fullCover = 330.0;

  final Song song;
  final Size size;

  static double scaleFor(Size size) =>
      bounded(math.min(size.width / 760, size.height / 440), 1, 1.6);

  static double roomyFor(Size size) => bounded((size.width - 900) / 400, 0, 1);

  static double padFor(Size size) => bounded(size.height * 0.05, 16, 36);

  static double _roomFor(Size size) =>
      math.max(64, size.height - top - padFor(size) - 60 - 84 * scaleFor(size));

  static WideCard _cardFor(Size size) => WideCard.of(
    size,
    cover: math.min(WideCard.coverFor(size, 0, aside: true), _roomFor(size)),
  );

  static double coverFor(Size size) => lerpDouble(
    math.min(size.width * 0.36, math.min(_roomFor(size), 560)),
    _cardFor(size).width,
    roomyFor(size),
  )!;

  static double coverLeft(Size size) =>
      lerpDouble(padFor(size), _cardFor(size).left, roomyFor(size))!;

  static (double, double) lyricsSpan(Size size) {
    final pad = padFor(size);
    final card = _cardFor(size);
    final t = roomyFor(size);
    final usual = coverFor(size) + pad * 2.5;
    return (
      lerpDouble(usual, card.wordsLeft, t)!,
      lerpDouble(size.width - usual - pad, card.wordsWidth, t)!,
    );
  }

  static double lyricsScale(Size size) {
    final usual = math.min(size.width / 900, size.height / 520);
    final wide = WideCard.lyricsScale(
      Size(_cardFor(size).wordsWidth, size.height - top - padFor(size)),
    );
    return lerpDouble(bounded(usual, 0.75, 1.3), wide, roomyFor(size))!;
  }

  @override
  Widget build(BuildContext context) {
    final t = roomyFor(size);
    final cover = coverFor(size);
    final k = lerpDouble(
      scaleFor(size),
      math.min(scaleFor(size), math.max(1.0, cover / fullCover)),
      t,
    )!;
    final left = coverLeft(size);
    final (words, width) = lyricsSpan(size);
    final extras = cover >= extrasFrom;
    return Padding(
      padding: EdgeInsets.fromLTRB(left, top, 0, padFor(size)),
      child: Row(
        children: [
          SizedBox(
            width: cover,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WindowCover(
                  coverKey: song.coverKey,
                  size: cover,
                  radius: 14 * k,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SongTitle(song: song, size: 18 * k),
                    ),
                    if (extras) SongButtons(song: song, size: 22 * k),
                  ],
                ),
                const SizedBox(height: 28, child: PlayerSeekBar()),
                Center(
                  child: Transport(size: 36 * k, extras: extras),
                ),
              ],
            ),
          ),
          SizedBox(width: words - left - cover),
          SizedBox(
            width: width,
            child: ScaledLyrics(song: song, scale: lyricsScale(size), air: t),
          ),
        ],
      ),
    );
  }
}

class PanelModel extends StatefulWidget {
  const PanelModel({super.key, required this.song});

  static const wideFrom = 560.0;
  static const wideRatio = 1.05;
  static const lyricsBelow = 180.0;

  final Song song;

  static double scaleFor(Size size) =>
      bounded(math.min(size.width / 360, size.height / 560), 1, 1.7);

  static bool wide(Size size) =>
      size.width >= wideFrom && size.width >= size.height * wideRatio;

  @override
  State<PanelModel> createState() => _PanelModelState();
}

class _PanelModelState extends State<PanelModel> {
  bool _lyrics = false;

  Widget _cover(double side, double k) =>
      WindowCover(coverKey: widget.song.coverKey, size: side, radius: 16 * k);

  Widget _stage(double k) {
    final song = widget.song;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      transitionBuilder: fadeSwitch,
      child: _lyrics
          ? ScaledLyrics(
              key: const ValueKey('lyrics'),
              song: song,
              scale: bounded(k * 0.85, 0.8, 1.3),
            )
          : LayoutBuilder(
              key: const ValueKey('cover'),
              builder: (context, c) {
                final side = c.maxWidth;
                if (c.maxHeight - side < PanelModel.lyricsBelow) {
                  return Center(child: _cover(c.biggest.shortestSide, k));
                }
                return Column(
                  children: [
                    _cover(side, k),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ScaledLyrics(
                        song: song,
                        scale: bounded(side / 420, 0.7, 1),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _card(double k) {
    return AppGlass.surface(
      shape: LiquidRoundedSuperellipse(borderRadius: 22 * k),
      child: Padding(
        padding: EdgeInsets.fromLTRB(18 * k, 14 * k, 8 * k, 6 * k),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: SongTitle(song: widget.song, size: 17 * k),
                ),
                IconButton(
                  tooltip: context.l.lyrics,
                  iconSize: 24 * k,
                  icon: Icon(
                    Icons.lyrics_outlined,
                    color: _lyrics ? Colors.white : Colors.white54,
                  ),
                  onPressed: () => setState(() => _lyrics = !_lyrics),
                ),
              ],
            ),
            Padding(
              padding: EdgeInsets.only(right: 10 * k),
              child: const PlayerSeekBar(),
            ),
            Padding(
              padding: EdgeInsets.only(right: 10 * k),
              child: FittedBox(child: Transport(size: 44 * k)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: PlayerBackdrop()),
        LayoutBuilder(
          builder: (context, c) {
            final size = c.biggest;
            if (PanelModel.wide(size)) {
              return WideLayout(song: widget.song, size: size);
            }
            final k = PanelModel.scaleFor(size);
            final pad = 16 * k;
            return Padding(
              padding: EdgeInsets.fromLTRB(pad, 32, pad, pad),
              child: Column(
                children: [
                  Expanded(child: _stage(k)),
                  SizedBox(height: 14 * k),
                  _card(k),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class SmallModel extends StatelessWidget {
  const SmallModel({super.key, required this.song, required this.hover});

  static const stackExtra = 120.0;
  static const stackFrom = 160.0;
  static const lyricsFrom = 170.0;

  final Song song;
  final bool hover;

  static bool stacked(Size size) =>
      size.width >= stackFrom && size.height >= size.width + stackExtra;

  static bool lyricsBelow(Size size) =>
      stacked(size) && size.height - size.width - 150 >= lyricsFrom;

  Widget _stacked(Size size) {
    final pad = bounded(size.width * 0.06, 12, 18);
    final lyrics = lyricsBelow(size);
    final cover = size.width - pad * 2;
    return Stack(
      children: [
        const Positioned.fill(child: PlayerBackdrop()),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 32, pad, pad),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (lyrics)
                WindowCover(coverKey: song.coverKey, size: cover, radius: 12)
              else
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, c) => WindowCover(
                      coverKey: song.coverKey,
                      size: c.biggest.shortestSide,
                      radius: 12,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              SongTitle(song: song, size: bounded(size.width * 0.06, 13, 17)),
              SizedBox(
                height: 28,
                child: PlayerSeekBar(times: size.width >= 220),
              ),
              Center(
                child: Transport(size: bounded(size.width * 0.15, 28, 40)),
              ),
              if (lyrics) ...[
                const SizedBox(height: 8),
                Expanded(
                  child: ScaledLyrics(
                    song: song,
                    scale: bounded(size.width / 380, 0.55, 0.8),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest;
        if (stacked(size)) return _stacked(size);
        final side = size.longestSide;
        final short = size.shortestSide;
        final inset = bounded(short * 0.06, 10, 18);
        return Stack(
          fit: StackFit.expand,
          children: [
            ClipRect(
              child: OverflowBox(
                maxWidth: side,
                maxHeight: side,
                child: CoverArt(
                  coverKey: song.coverKey,
                  size: side,
                  radius: 0,
                  pixels: EggFont.pixelsOf(context),
                  smooth: EggFont.smoothOf(context),
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00000000),
                    Color(0x00000000),
                    Color(0xD9000000),
                  ],
                  stops: [0, 0.45, 1],
                ),
              ),
            ),
            Positioned(
              left: inset,
              right: inset,
              bottom: inset * 0.85,
              child: SongTitle(
                song: song,
                size: bounded(short * 0.065, 12, 20),
              ),
            ),
            IgnorePointer(
              ignoring: !hover,
              child: AnimatedOpacity(
                duration: PlayerWindow.fade,
                opacity: hover ? 1 : 0,
                child: ColoredBox(
                  color: const Color(0x73000000),
                  child: Center(
                    child: FittedBox(
                      child: Transport(size: bounded(short * 0.2, 28, 64)),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class LongModel extends StatelessWidget {
  const LongModel({super.key, required this.song});

  static const tallFrom = 152.0;
  static const coverShare = 0.4;
  static const timesFrom = 380.0;
  static const lyricsFrom = 640.0;
  static const wideFrom = 300.0;

  final Song song;

  static double scaleFor(double height) => bounded(height / 160, 1, 1.5);

  static double lyricsScale(double height) => bounded(height / 320, 0.5, 0.9);

  Widget _info({required double k, required bool times, bool short = false}) {
    if (short) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SongTitle(song: song, size: 14),
          SizedBox(height: 24, child: PlayerSeekBar(times: times)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SongTitle(song: song, size: 16 * k),
        const Spacer(),
        SizedBox(height: 28, child: PlayerSeekBar(times: times)),
        Center(child: Transport(size: 28 * k)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: PlayerBackdrop()),
        LayoutBuilder(
          builder: (context, c) {
            final size = c.biggest;
            final withLyrics = size.width >= lyricsFrom;
            if (withLyrics && size.height >= wideFrom) {
              return WideLayout(song: song, size: size);
            }
            final tall = size.height >= tallFrom;
            final k = tall ? scaleFor(size.height) : 1.0;
            final pad = tall ? 14.0 * k : 10.0;
            final cover = math.min(
              size.height - pad * 2,
              size.width * coverShare,
            );
            final transport = SizedBox(
              width: math.min(28 * Transport.widthRatio, size.width * 0.36),
              child: const Transport(size: 28),
            );
            return Padding(
              padding: EdgeInsets.all(pad),
              child: Row(
                children: [
                  WindowCover(
                    coverKey: song.coverKey,
                    size: cover,
                    radius: 10 * k,
                  ),
                  SizedBox(width: 14 * k),
                  if (withLyrics) ...[
                    SizedBox(
                      width: bounded(size.width * 0.28, 200, 320),
                      child: _info(k: k, times: true, short: !tall),
                    ),
                    SizedBox(width: 20 * k),
                    Expanded(
                      child: tall
                          ? ScaledLyrics(
                              song: song,
                              scale: lyricsScale(size.height),
                            )
                          : NowLyricLine(
                              song: song,
                              size: bounded(size.height * 0.16, 14, 18),
                              center: true,
                            ),
                    ),
                    if (!tall) ...[const SizedBox(width: 12), transport],
                  ] else if (tall)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SongTitle(song: song, size: 16 * k),
                          NowLyricLine(song: song),
                          const Spacer(),
                          SizedBox(
                            height: 28,
                            child: PlayerSeekBar(
                              times: size.width >= timesFrom,
                            ),
                          ),
                          Center(child: Transport(size: 28 * k)),
                        ],
                      ),
                    )
                  else ...[
                    Expanded(child: _info(k: k, times: false, short: true)),
                    transport,
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class NowLyricLine extends StatelessWidget {
  const NowLyricLine({
    super.key,
    required this.song,
    this.size = 12,
    this.center = false,
  });

  static const style = TextStyle(
    color: Colors.white70,
    fontFamily: 'Inter',
    fontSize: 12,
    height: 1.4,
  );

  final Song song;
  final double size;
  final bool center;

  static String lineAt(Lyrics lyrics, Duration position) {
    final i = lyrics.indexAt(position);
    return i < 0 ? '' : lyrics.lines[i].text.trim();
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<LyricsService?>();
    if (service == null) return const SizedBox.shrink();
    final player = context.read<PlayerController>();
    return FutureBuilder<Lyrics?>(
      key: ValueKey(song.id),
      future: service.load(song),
      builder: (context, snap) {
        final lyrics = snap.data;
        if (lyrics == null || !lyrics.synced || lyrics.lines.isEmpty) {
          return const SizedBox.shrink();
        }
        final line = Padding(
          padding: EdgeInsets.only(top: center ? 0 : 4),
          child: StreamBuilder<Duration>(
            stream: player.positionStream,
            initialData: player.position,
            builder: (context, s) {
              final text = lineAt(lyrics, s.data ?? Duration.zero);
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: fadeSwitch,
                child: Text(
                  text,
                  key: ValueKey(text),
                  maxLines: center ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: center ? TextAlign.center : TextAlign.start,
                  style: center
                      ? style.copyWith(
                          color: Colors.white,
                          fontSize: size,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        )
                      : style.copyWith(fontSize: size),
                ),
              );
            },
          ),
        );
        return center ? Center(child: line) : line;
      },
    );
  }
}
