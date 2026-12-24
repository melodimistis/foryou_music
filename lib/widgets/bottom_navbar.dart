import 'dart:async';

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';

import '../models/song.dart';
import '../providers/player_controller.dart';
import '../services/covers/blurred_cover.dart';
import 'app_glass.dart';
import '../pages/music_player.dart';
import 'player_morph.dart';
import 'song_credit.dart';
import '../l10n/l10n.dart';

class NavDestination {
  const NavDestination(this.label, this.icon);

  final String Function(AppLocalizations l) label;
  final IconData icon;
}

class BottomNavbar extends StatefulWidget {
  final int currentIndex;
  final Function(int) onTap;
  final VoidCallback onSearchTap;

  const BottomNavbar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.onSearchTap,
  });

  static const double sideMargin = 16;
  static const double bottomGap = 10;
  static const double navHeight = 62;
  static const double miniHeight = 58;
  static const double pillGap = 8;
  static const heroTag = 'now-playing-dock';

  static final destinations = [
    NavDestination((l) => l.navHome, Icons.home_rounded),
    NavDestination((l) => l.navSearch, Icons.search_rounded),
    NavDestination((l) => l.navLibraries, Icons.library_music_rounded),
  ];

  static double extent(BuildContext context, {required bool hasSong}) =>
      MediaQuery.viewPaddingOf(context).bottom +
      bottomGap +
      navHeight +
      (hasSong ? miniHeight + pillGap : 0);

  static Widget shuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromContext,
    BuildContext toContext,
  ) {
    final to = toContext.widget as Hero;
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.bottomCenter,
        minHeight: 0,
        maxHeight: double.infinity,
        child: to.child,
      ),
    );
  }

  @override
  State<BottomNavbar> createState() => _BottomNavbarState();
}

class _BottomNavbarState extends State<BottomNavbar> {
  final _lift = DockLift();

  @override
  void dispose() {
    _lift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final song = context
        .select<PlayerController, (Song?, int)>((p) => (p.current, p.revision))
        .$1;
    final below =
        MediaQuery.viewPaddingOf(context).bottom + BottomNavbar.bottomGap;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        BottomNavbar.sideMargin,
        0,
        BottomNavbar.sideMargin,
        below,
      ),
      child: Hero(
        tag: BottomNavbar.heroTag,
        flightShuttleBuilder: BottomNavbar.shuttle,
        child: Material(
          type: MaterialType.transparency,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DockReveal(
                  child: song == null
                      ? null
                      : Padding(
                          padding: const EdgeInsets.only(
                            bottom: BottomNavbar.pillGap,
                          ),
                          child: DockPill(
                            lift: _lift,
                            page: (key) => MusicPlayerPage(key: key),
                            copy: _MiniPlayer(song: song, bare: true),
                            child: _MiniPlayer(song: song),
                          ),
                        ),
                ),
                DockSink(
                  lift: _lift,
                  by: BottomNavbar.navHeight + below + BottomNavbar.pillGap,
                  child: _NavPill(
                    currentIndex: widget.currentIndex,
                    onSelect: (i) =>
                        i == 1 ? widget.onSearchTap() : widget.onTap(i),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DockReveal extends StatelessWidget {
  const DockReveal({super.key, required this.child});

  static const _duration = Duration(milliseconds: 380);

  final Widget? child;

  static Widget _popOut(Widget child, Animation<double> animation) =>
      FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.85, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          ),
          alignment: Alignment.bottomCenter,
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final child = this.child;
    final shown = child == null
        ? const SizedBox(key: ValueKey('none'), width: double.infinity)
        : KeyedSubtree(key: const ValueKey('player'), child: child);
    if (!TickerMode.valuesOf(context).enabled) return shown;
    return AnimatedSize(
      duration: _duration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: AnimatedSwitcher(
        duration: _duration,
        transitionBuilder: _popOut,
        child: shown,
      ),
    );
  }
}

class GlassPill extends StatelessWidget {
  const GlassPill({
    super.key,
    required this.height,
    required this.child,
    this.shade = AppGlass.dockShade,
  });

  final double height;
  final Widget child;
  final double shade;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: AppGlass.surface(
        shape: LiquidRoundedSuperellipse(borderRadius: height / 2),
        shade: shade,
        child: child,
      ),
    );
  }
}

class _NavPill extends StatelessWidget {
  const _NavPill({required this.currentIndex, required this.onSelect});

  final int currentIndex;
  final ValueChanged<int> onSelect;

  static const _inset = 5.0;

  @override
  Widget build(BuildContext context) {
    final count = BottomNavbar.destinations.length;
    final active = currentIndex.clamp(0, count - 1);
    return GlassPill(
      height: BottomNavbar.navHeight,
      child: Padding(
        padding: const EdgeInsets.all(_inset),
        child: Stack(
          children: [
            AnimatedAlign(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              alignment: Alignment(-1 + 2 * active / (count - 1), 0),
              child: FractionallySizedBox(
                widthFactor: 1 / count,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(
                      (BottomNavbar.navHeight - _inset * 2) / 2,
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (final (i, d) in BottomNavbar.destinations.indexed)
                  Expanded(
                    child: _NavItem(
                      destination: d,
                      active: i == active,
                      onTap: () => onSelect(i),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.destination,
    required this.active,
    required this.onTap,
  });

  final NavDestination destination;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? Colors.white : Colors.white60;
    return Semantics(
      button: true,
      selected: active,
      label: destination.label(context.l),
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(26),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(destination.icon, color: color, size: 24),
            const SizedBox(height: 2),
            Text(
              destination.label(context.l),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontFamily: 'Inter',
                fontSize: 11,
                height: 1.1,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer({required this.song, this.bare = false});

  final Song song;
  final bool bare;

  @override
  Widget build(BuildContext context) {
    unawaited(BlurredCover.of(song.coverKey));
    final player = context.read<PlayerController>();
    final isPlaying = context.select<PlayerController, bool>(
      (p) => p.isPlaying,
    );
    final hasNext = context.select<PlayerController, bool>((p) => p.hasNext);
    final duration = context.select<PlayerController, Duration>(
      (p) => p.duration,
    );

    final content = Stack(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => MusicPlayerPage.open(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 6, 8),
            child: Row(
              children: [
                PillCover(coverKey: song.coverKey),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontFamily: 'Inter',
                          fontSize: 14,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SongCredit(
                        song,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontFamily: 'Inter',
                          fontSize: 12,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: isPlaying ? context.l.pause : context.l.play,
                  icon: Icon(
                    isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 30,
                  ),
                  color: Colors.white,
                  onPressed: player.togglePlay,
                ),
                IconButton(
                  tooltip: context.l.next,
                  icon: const Icon(Icons.fast_forward_rounded, size: 26),
                  color: Colors.white,
                  disabledColor: Colors.white30,
                  onPressed: hasNext ? player.next : null,
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 62,
          right: 112,
          bottom: 7,
          child: StreamBuilder<Duration>(
            stream: player.positionStream,
            initialData: player.position,
            builder: (context, snap) =>
                _Progress(position: snap.data!, duration: duration),
          ),
        ),
      ],
    );
    if (bare) return content;
    return GlassPill(height: BottomNavbar.miniHeight, child: content);
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.position, required this.duration});

  final Duration position;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final total = duration.inMilliseconds;
    final value = total <= 0
        ? 0.0
        : (position.inMilliseconds / total).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(1),
      child: LinearProgressIndicator(
        value: value,
        minHeight: 2,
        backgroundColor: Colors.white12,
        color: Colors.white70,
      ),
    );
  }
}
