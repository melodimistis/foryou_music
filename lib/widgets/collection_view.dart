import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/format.dart';
import '../app/layout.dart';
import '../app/theme.dart';
import '../models/cover_owner.dart';
import '../models/song.dart';
import '../providers/collections_controller.dart';
import '../providers/custom_covers_controller.dart';
import '../providers/player_controller.dart';
import 'add_to_playlist_sheet.dart';
import 'context_menu.dart';
import 'menu_actions.dart';
import 'song_swipe.dart';
import 'tips.dart';
import 'cover_art.dart';
import 'cover_flight.dart';
import '../services/haptics.dart';
import '../l10n/l10n.dart';
import 'yoru_typing.dart';
import 'rounded_ink.dart';

String playlistCoverOf(
  BuildContext context,
  String playlistId,
  Iterable<Song> songs,
) =>
    context.watch<CustomCoversController?>()?.coverOf(
      CoverOwner.playlist,
      playlistId,
    ) ??
    coverOf(songs);

String coverOf(Iterable<Song> songs) =>
    songs.firstWhere((s) => s.hasCover, orElse: () => _noCover).coverKey;

const _noCover = Song(id: '', title: '', artist: '', uri: '', sourceId: '');

String artistsSummary(Iterable<Song> songs) {
  final names = <String>[];
  for (final s in songs) {
    final a = s.artist.trim();
    if (a.isNotEmpty && !names.contains(a)) names.add(a);
    if (names.length > 2) break;
  }
  if (names.length <= 2) return names.join(', ');
  return '${names.take(2).join(', ')}, ...';
}

class CollectionView extends StatelessWidget {
  const CollectionView({
    super.key,
    required this.title,
    required this.subtitle,
    required this.songs,
    this.meta = '',
    this.coverKey,
    this.flight,
    this.showFavourite = true,
    this.numberOf,
    this.subtitleOf,
    this.subtitleLine,
    this.onRemove,
    this.emptyMessage,
    this.playOptions,
    this.shuffleOptions,
  });

  final String title;
  final String subtitle;
  final String meta;
  final List<Song> songs;
  final String? coverKey;
  final CoverFlight? flight;
  final bool showFavourite;
  final int Function(Song song, int index)? numberOf;
  final String Function(Song song)? subtitleOf;
  final String Function(DateTime now)? subtitleLine;
  final void Function(Song song, int index)? onRemove;
  final String? emptyMessage;
  final MenuActionsBuilder? playOptions;
  final MenuActionsBuilder? shuffleOptions;

  static const tableFrom = 640.0;

  @override
  Widget build(BuildContext context) {
    final currentId = context.select<PlayerController, String?>(
      (p) => p.current?.id,
    );
    final ids = [for (final s in songs) s.id];
    final allFav = context.select<CollectionsController, bool>(
      (c) => c.allFavourite(ids),
    );
    final durationMs = songs.fold(0, (sum, s) => sum + s.durationMs);
    final stats = [
      context.l.songCount(songs.length),
      if (durationMs > 0) formatLength(durationMs, context.l),
    ];

    Widget actionIcons() => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showFavourite)
          IconButton(
            tooltip: allFav ? context.l.unfavouriteAll : context.l.favouriteAll,
            icon: Icon(
              allFav ? Icons.star_rounded : Icons.star_outline_rounded,
              color: Colors.white,
            ),
            onPressed: () {
              Haptics.favourite();
              context.read<CollectionsController>().setFavourite(ids, !allFav);
            },
          ),
        IconButton(
          tooltip: context.l.addToPlaylist,
          icon: const Icon(Icons.add_rounded, color: Colors.white),
          onPressed: () => showAddToPlaylist(context, ids),
        ),
      ],
    );

    final playable = songs.any((s) => s.available);
    Widget playButtons() => PlayButtons(
      onPlay: () => context.read<PlayerController>().playCollection(songs),
      onShuffle: () =>
          context.read<PlayerController>().playCollection(songs, shuffle: true),
      playOptions: playOptions,
      shuffleOptions: shuffleOptions,
    );

    final mini = AppLayout.on(context) == AppLayout.mini;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= tableFrom;
        final side = mini ? 24.0 : (wide ? 28.0 : 20.0);
        final top = MediaQuery.paddingOf(context).top;
        final bottom = MediaQuery.paddingOf(context).bottom;
        return ListView(
          padding: EdgeInsets.fromLTRB(
            side,
            top + (mini ? 4 : 20),
            side,
            bottom + 24,
          ),
          children: [
            if (wide || mini)
              _WideHeader(
                compact: mini,
                title: title,
                subtitle: subtitle,
                subtitleLine: subtitleLine,
                meta: meta,
                coverKey: coverKey ?? coverOf(songs),
                flight: flight,
                stats: stats,
                actions: songs.isEmpty ? null : actionIcons(),
                play: playable ? playButtons() : null,
              )
            else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CoverLanding(
                    flight: flight,
                    cover: CoverArt(
                      coverKey: coverKey ?? coverOf(songs),
                      size: 128,
                      radius: 12,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontFamily: 'Inter',
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          subtitleText(
                            subtitle,
                            subtitleLine,
                            const TextStyle(
                              color: Colors.white70,
                              fontFamily: 'Inter',
                              fontSize: 15,
                            ),
                          ),
                        ],
                        if (meta.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            meta,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontFamily: 'Inter',
                              fontSize: 13,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          stats.join(' · '),
                          style: const TextStyle(
                            color: Colors.white38,
                            fontFamily: 'Inter',
                            fontSize: 12,
                          ),
                        ),
                        if (songs.isNotEmpty) actionIcons(),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (playable) ...[playButtons(), const SizedBox(height: 12)],
            ],
            if (wide && songs.isNotEmpty) const _TableHead(),
            if (songs.isEmpty)
              Padding(
                padding: EdgeInsets.only(top: mini ? 8 : 40),
                child: Center(
                  child: Text(
                    emptyMessage ?? context.l.noSongsHereYet,
                    style: const TextStyle(
                      color: Colors.white38,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
              ),
            for (final (i, song) in songs.indexed)
              SongSwipe(
                key: ValueKey(song.id),
                song: song,
                allowFavourite: showFavourite,
                onDelete: onRemove == null ? null : () => onRemove!(song, i),
                child: MenuTarget(
                  actions: (context) => songActions(
                    context,
                    song,
                    onDelete: onRemove == null
                        ? null
                        : () => onRemove!(song, i),
                  ),
                  child: TrackRow(
                    number: numberOf?.call(song, i) ?? i + 1,
                    title: song.title,
                    subtitle:
                        subtitleOf?.call(song) ??
                        artistOrUnknown(song.artist, context.l),
                    active: song.id == currentId,
                    enabled: song.available,
                    coverKey: wide && numberOf == null ? song.coverKey : null,
                    plays: wide ? song.playCount : null,
                    length: wide ? formatDuration(song.durationMs) : null,
                    onTap: () => context.read<PlayerController>().playQueue(
                      songs,
                      startIndex: i,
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

class _WideHeader extends StatelessWidget {
  const _WideHeader({
    this.compact = false,
    required this.title,
    required this.subtitle,
    this.subtitleLine,
    required this.meta,
    required this.coverKey,
    required this.flight,
    required this.stats,
    this.actions,
    this.play,
  });

  final bool compact;
  final String title;
  final String subtitle;
  final String Function(DateTime now)? subtitleLine;
  final String meta;
  final String coverKey;
  final CoverFlight? flight;
  final List<String> stats;
  final Widget? actions;
  final Widget? play;

  @override
  Widget build(BuildContext context) {
    final icons = [Icons.play_circle_outline_rounded, Icons.timer_outlined];
    return Container(
      margin: EdgeInsets.only(bottom: compact ? 12 : 20),
      padding: EdgeInsets.all(compact ? 12 : 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x24FFFFFF), Color(0x08FFFFFF)],
        ),
      ),
      child: Row(
        crossAxisAlignment: compact
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.end,
        children: [
          CoverLanding(
            flight: flight,
            cover: CoverArt(
              coverKey: coverKey,
              size: compact ? 112 : 200,
              radius: compact ? 12 : 14,
            ),
          ),
          SizedBox(width: compact ? 18 : 28),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: compact ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontFamily: 'Inter',
                    fontSize: compact ? 23 : 38,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  SizedBox(height: compact ? 3 : 6),
                  subtitleText(
                    subtitle,
                    subtitleLine,
                    TextStyle(
                      color: Colors.white70,
                      fontFamily: 'Inter',
                      fontSize: compact ? 14 : 16,
                    ),
                  ),
                ],
                if (compact) ...[
                  const SizedBox(height: 2),
                  Text(
                    [if (meta.isNotEmpty) meta, ...stats].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontFamily: 'Inter',
                      fontSize: 12,
                    ),
                  ),
                ] else ...[
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      meta,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontFamily: 'Inter',
                        fontSize: 13,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 18,
                    runSpacing: 6,
                    children: [
                      for (final (i, text) in stats.indexed)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icons[i], color: Colors.white70, size: 18),
                            const SizedBox(width: 6),
                            Text(
                              text,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontFamily: 'Inter',
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
                SizedBox(height: compact ? 8 : 16),
                Row(
                  children: [
                    if (play != null)
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 300),
                          child: play,
                        ),
                      ),
                    if (play != null && actions != null)
                      const SizedBox(width: 8),
                    ?actions,
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TableHead extends StatelessWidget {
  const _TableHead();

  static const style = TextStyle(
    color: Colors.white54,
    fontFamily: 'Inter',
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(
                width: TrackRow.numberWidth,
                child: Text('#', style: style),
              ),
              Expanded(child: Text(context.l.columnName, style: style)),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: TrackRow.playsWidth,
                ),
                child: Text(
                  context.l.columnPlays,
                  textAlign: TextAlign.end,
                  style: style,
                ),
              ),
              SizedBox(
                width: TrackRow.lengthWidth,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Icon(
                    Icons.timer_outlined,
                    color: Colors.white54,
                    size: 16,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Divider(height: 1, color: Colors.white12),
        ],
      ),
    );
  }
}

class PlayButtons extends StatelessWidget {
  const PlayButtons({
    super.key,
    required this.onPlay,
    required this.onShuffle,
    this.playOptions,
    this.shuffleOptions,
  });

  final VoidCallback onPlay;
  final VoidCallback onShuffle;
  final MenuActionsBuilder? playOptions;
  final MenuActionsBuilder? shuffleOptions;

  @override
  Widget build(BuildContext context) {
    if (playOptions != null || shuffleOptions != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Tip.playOptions.showOnce(context);
      });
    }
    return Row(
      children: [
        Expanded(
          child: _PillButton(
            label: context.l.play,
            icon: Icons.play_arrow_rounded,
            filled: true,
            onTap: onPlay,
            options: playOptions,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _PillButton(
            label: context.l.shuffle,
            icon: Icons.shuffle_rounded,
            filled: false,
            onTap: onShuffle,
            options: shuffleOptions,
          ),
        ),
      ],
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.icon,
    required this.filled,
    required this.onTap,
    this.options,
  });

  final String label;
  final IconData icon;
  final bool filled;
  final VoidCallback onTap;
  final MenuActionsBuilder? options;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.black : Colors.white;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
    );
    final button = Material(
      color: filled ? Colors.white : Colors.white.withValues(alpha: 0.12),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: fg, size: 22),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final opts = options;
    if (opts == null) return button;
    return MenuTarget(actions: opts, child: button);
  }
}

class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.number,
    required this.title,
    required this.subtitle,
    required this.active,
    required this.enabled,
    required this.onTap,
    this.coverKey,
    this.plays,
    this.length,
  });

  static const numberWidth = 28.0;
  static const playsWidth = 80.0;
  static const lengthWidth = 72.0;

  final String? coverKey;
  final int? plays;
  final String? length;
  final int number;
  final String title;
  final String subtitle;
  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: RoomyInk(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: numberWidth,
                child: active
                    ? const Align(
                        alignment: Alignment.centerLeft,
                        child: Icon(
                          Icons.graphic_eq_rounded,
                          color: AppColors.accent,
                          size: 18,
                        ),
                      )
                    : Text(
                        '$number',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontFamily: 'Inter',
                          fontSize: 16,
                        ),
                      ),
              ),
              if (coverKey case final key?) ...[
                CoverArt(coverKey: key, size: 40, radius: 6),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontFamily: 'Inter',
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              if (plays case final n?)
                SizedBox(
                  width: playsWidth,
                  child: Text(
                    '$n',
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontFamily: 'Inter',
                      fontSize: 13,
                    ),
                  ),
                ),
              if (length case final t?)
                SizedBox(
                  width: lengthWidth,
                  child: Text(
                    t,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontFamily: 'Inter',
                      fontSize: 13,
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
