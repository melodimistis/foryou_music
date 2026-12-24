import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/format.dart';
import '../app/layout.dart';
import '../models/album.dart';
import '../models/song.dart';
import '../pages/album.dart';
import '../pages/artist.dart';
import '../providers/collections_controller.dart';
import '../providers/library_controller.dart';
import '../providers/player_controller.dart';
import '../providers/settings_controller.dart';
import '../providers/yoru_controller.dart';
import '../services/search_picks.dart';
import '../services/yoru_lines.dart';
import 'context_menu.dart';
import 'cover_art.dart';
import 'cover_flight.dart';
import 'menu_actions.dart';
import '../l10n/l10n.dart';
import 'yoru_typing.dart';
import 'rounded_ink.dart';
import 'faded_edges.dart';

class RecentSearch {
  RecentSearch._();

  static String song(Song s) => 'song:${s.id}';
  static String album(Album a) => 'album:${a.id}';
  static String artist(Artist a) => 'artist:${a.id}';

  static void remember(BuildContext context, String key) =>
      context.read<SettingsController?>()?.rememberSearch(key);
}

class SearchStart extends StatelessWidget {
  const SearchStart({super.key, required this.onQuery, required this.empty});

  static const browseLimit = 8;

  static ((int, bool, int, String), SearchPick?)? _cache;

  @visibleForTesting
  static void forget() => _cache = null;

  final ValueChanged<String> onQuery;
  final Widget empty;

  @override
  Widget build(BuildContext context) => QuarterBuilder(builder: _body);

  Widget _body(BuildContext context, DateTime now) {
    final lib = context.watch<LibraryController>();
    final settings = context.watch<SettingsController?>();
    final collections = context.watch<CollectionsController?>();
    final yoru = context.watch<YoruController?>();
    final yoruOn = yoru?.enabled ?? false;

    final recents = <(String, Widget)>[];
    for (final key in settings?.recentSearches ?? const <String>[]) {
      final row = _recentRow(context, key, lib);
      if (row != null) recents.add((key, row));
    }

    final recent = lib.recentlyPlayed;
    final l = context.l;
    final stamp = (quarterSeed(now), yoruOn, lib.songs.length, l.localeName);
    final cached = _cache;
    final pick = cached != null && cached.$1 == stamp
        ? cached.$2
        : searchPick(
            lib.songs,
            now: now,
            yoru: yoruOn,
            lastPlayed: recent.isEmpty ? null : recent.first,
            favouriteIds: collections?.favouriteIds ?? const [],
            likedGenres: yoruOn ? yoru!.genres : const [],
            skipped: lib.skippedIds,
            words: l,
          );
    _cache = (stamp, pick);

    final plays = {
      for (final a in lib.artists)
        a: a.songs.fold(0, (sum, s) => sum + s.playCount),
    };
    final browse =
        [
          for (final a in lib.artists)
            if (a.name.trim().isNotEmpty) a,
        ]..sort((a, b) {
          final c = plays[b]!.compareTo(plays[a]!);
          return c != 0 ? c : a.name.compareTo(b.name);
        });

    if (recents.isEmpty && pick == null && browse.isEmpty) return empty;

    return ScrollFade(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          if (recents.isNotEmpty) ...[
            _Heading(
              l.recentSearches,
              action: TextButton(
                onPressed: () => settings?.clearSearches(),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white54,
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(
                  l.clear,
                  style: const TextStyle(fontFamily: 'Inter'),
                ),
              ),
            ),
            for (final (key, row) in recents)
              Row(
                key: ValueKey(key),
                children: [
                  Expanded(child: row),
                  IconButton(
                    tooltip: l.remove,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    color: Colors.white38,
                    onPressed: () => settings?.forgetSearch(key),
                  ),
                ],
              ),
          ],
          if (pick != null) ...[
            _Heading(l.forYouRightNow),
            PickShelf(pick: pick),
          ],
          if (browse.isNotEmpty) ...[
            _Heading(l.browse),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final a in browse.take(browseLimit))
                    ActionChip(
                      label: Text(a.name),
                      labelStyle: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'Inter',
                        fontSize: 13,
                      ),
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onPressed: () => onQuery(a.name),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget? _recentRow(BuildContext context, String key, LibraryController lib) {
    final i = key.indexOf(':');
    if (i < 0) return null;
    final kind = key.substring(0, i);
    final id = key.substring(i + 1);
    switch (kind) {
      case 'song':
        final s = lib.songById(id);
        if (s == null) return null;
        return MenuTarget(
          actions: (context) => songActions(context, s),
          child: SearchRow(
            title: s.title,
            subtitle: context.l.kindSong(artistOrUnknown(s.artist, context.l)),
            coverKey: s.coverKey,
            onTap: s.available
                ? (_) {
                    RecentSearch.remember(context, key);
                    context.read<PlayerController>().playQueue([s]);
                  }
                : null,
          ),
        );
      case 'album':
        final a = lib.albums.where((a) => a.id == id).firstOrNull;
        if (a == null) return null;
        return SearchRow(
          title: a.title,
          subtitle: context.l.kindAlbum(artistOrUnknown(a.artist, context.l)),
          coverKey: a.coverKey,
          onTap: (cover) {
            RecentSearch.remember(context, key);
            AlbumPage.open(context, a, cover);
          },
        );
      case 'artist':
        final a = lib.artists.where((a) => a.id == id).firstOrNull;
        if (a == null) return null;
        return SearchRow(
          title: a.name,
          subtitle: context.l.kindArtist,
          coverKey: a.coverKey,
          circle: true,
          onTap: (_) {
            RecentSearch.remember(context, key);
            ArtistPage.open(context, a);
          },
        );
    }
    return null;
  }
}

class PickShelf extends StatelessWidget {
  const PickShelf({super.key, required this.pick});

  static const cardSize = 116.0;

  final SearchPick pick;

  @override
  Widget build(BuildContext context) {
    final songs = pick.songs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TypingText(
                pick.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              TypingText(
                pick.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white54,
                  fontFamily: 'Inter',
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: cardSize + roomForText(context, 46),
          child: ShelfScroll(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              itemCount: songs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, i) {
                final s = songs[i];
                return MenuTarget(
                  actions: (context) => songActions(context, s),
                  child: Align(
                    alignment: Alignment.topLeft,
                    widthFactor: 1,
                    child: RoomyInk(
                      room: RoomyInk.card,
                      borderRadius: RoomyInk.cardRadius,
                      onTap: () => context.read<PlayerController>().playQueue(
                        songs,
                        startIndex: i,
                      ),
                      child: SizedBox(
                        width: cardSize,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CoverArt(
                              coverKey: s.coverKey,
                              size: cardSize,
                              radius: 10,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontFamily: 'Inter',
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              artistOrUnknown(s.artist, context.l),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontFamily: 'Inter',
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class SearchRow extends StatelessWidget {
  const SearchRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.coverKey,
    required this.onTap,
    this.circle = false,
  });

  final String title;
  final String subtitle;
  final String coverKey;
  final ValueChanged<CoverFlight>? onTap;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final open = onTap;
    return CoverTakeoff(
      cover: CoverArt(coverKey: coverKey, size: 40, radius: 8, circle: circle),
      builder: (context, flight, cover) => Opacity(
        opacity: open == null ? 0.4 : 1,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: open == null ? null : () => open(flight),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            child: Row(
              children: [
                cover,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontFamily: 'Inter',
                          fontSize: 15,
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
                            fontSize: 11,
                          ),
                        ),
                    ],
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

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 14, 0, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white54,
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}
