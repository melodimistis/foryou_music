import 'dart:math';

import '../app/layout.dart';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/format.dart';
import '../easter_eggs/ambient/snow_ledge.dart';
import '../models/album.dart';
import '../models/song.dart';
import '../providers/collections_controller.dart';
import '../providers/library_controller.dart';
import '../providers/player_controller.dart';
import '../providers/yoru_controller.dart';
import '../services/greetings.dart';
import '../services/home_picks.dart';
import '../widgets/faded_edges.dart';
import '../widgets/cover_art.dart';
import '../widgets/cover_flight.dart';
import '../widgets/collection_view.dart';
import '../widgets/context_menu.dart';
import '../widgets/menu_actions.dart';
import '../widgets/song_credit.dart';
import '../widgets/yoru_headline.dart';
import 'album.dart';
import 'music_player.dart';
import 'playlist.dart';
import 'room.dart';
import '../models/listening_stats.dart';
import '../l10n/l10n.dart';
import '../services/yoru_lines.dart';
import '../widgets/yoru_typing.dart';
import '../widgets/rounded_ink.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _backToTop() => _scroll.animateTo(
    0,
    duration: const Duration(milliseconds: 600),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryController>();
    final yoruOn = context.select<YoruController, bool>((y) => y.enabled);
    final hasSong = context.select<PlayerController, bool>((p) => p.hasSong);
    final mq = MediaQuery.paddingOf(context);
    final player = context.read<PlayerController>();
    final phone = AppLayout.on(context) == AppLayout.phone;

    return ListView(
      controller: _scroll,
      padding: EdgeInsets.only(top: mq.top, bottom: mq.bottom + 24),
      children: [
        if (yoruOn) const YoruHeadline(),
        _Heading(
          context.l.homeAsAlways,
          line: yoruOn
              ? (at) => Greetings.random(
                  now: at,
                  random: Random(quarterSeed(at) * 7 + 3),
                  words: context.l,
                )
              : null,
        ),
        if (lib.mostPlayed.isNotEmpty)
          SizedBox(
            height: _BigSongCard.sizeOn(context).height,
            child: ShelfScroll(
              above: SnowLedge.room,
              child: ListView.separated(
                clipBehavior: Clip.none,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                itemCount: lib.mostPlayed.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, i) => _BigSongCard(
                  song: lib.mostPlayed[i],
                  onTap: () => player.playQueue(lib.mostPlayed, startIndex: i),
                ),
              ),
            ),
          )
        else
          _Hint(
            lib.isEmpty ? context.l.homeEmptyLibrary : context.l.homeEmptyPlays,
          ),
        if (lib.recentlyPlayed.isNotEmpty) ...[
          _Heading(context.l.homeRecently),
          _RecentGrid(
            songs: lib.recentlyPlayed,
            onTap: (i) => player.playQueue(lib.recentlyPlayed, startIndex: i),
          ),
        ],
        if (hasSong && phone) ...[
          _Heading(context.l.homeContinue),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: SnowLedge(radius: 28, child: _ContinueCard()),
          ),
        ],
        const _PlaylistShelf(),
        if (lib.favouriteAlbums.isNotEmpty) ...[
          _Heading(context.l.homeArtistAlbums),
          SizedBox(
            height: 116 + roomForText(context, 54),
            child: ShelfScroll(
              above: SnowLedge.room,
              child: ListView.separated(
                clipBehavior: Clip.none,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                itemCount: lib.favouriteAlbums.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, i) {
                  final album = lib.favouriteAlbums[i];
                  return MenuTarget(
                    actions: (context) => songsActions(context, [
                      for (final s in album.songs) s.id,
                    ]),
                    child: _AlbumTile(
                      album: album,
                      onTap: (cover) => AlbumPage.open(context, album, cover),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
        const _PicksShelves(),
        const SizedBox(height: 32),
        Center(
          child: TextButton(
            onPressed: _backToTop,
            child: Text(
              context.l.homeBackToTop,
              style: const TextStyle(
                color: Colors.white70,
                fontFamily: 'Inter',
                fontSize: 12,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.subtitle, this.line});

  final String title;
  final String? subtitle;
  final String Function(DateTime now)? line;

  static const _subtitleStyle = TextStyle(
    color: Colors.white70,
    fontFamily: 'Inter',
    fontSize: 13,
  );

  @override
  Widget build(BuildContext context) {
    final mini = AppLayout.on(context) == AppLayout.mini;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, mini ? 14 : 24, 24, mini ? 10 : 14),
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
          if (line case final line?)
            QuarterBuilder(
              builder: (context, now) =>
                  TypingText(line(now), style: _subtitleStyle),
            )
          else if (subtitle != null)
            Text(subtitle!, style: _subtitleStyle),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white54, fontFamily: 'Inter'),
      ),
    );
  }
}

class _BigSongCard extends StatelessWidget {
  const _BigSongCard({required this.song, required this.onTap});

  static const full = Size(176, 224);
  static const small = Size(144, 164);

  static Size sizeOn(BuildContext context) =>
      AppLayout.on(context) == AppLayout.mini ? small : full;

  final Song song;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final size = sizeOn(context);
    final mini = size == small;
    return MenuTarget(
      actions: (context) => songActions(context, song),
      child: GestureDetector(
        onTap: onTap,
        child: SnowLedge.card(
          radius: 14,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox.fromSize(
              size: size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FittedBox(
                    fit: BoxFit.cover,
                    child: CoverArt(
                      coverKey: song.coverKey,
                      size: size.height,
                      radius: 0,
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.45, 1],
                        colors: [Colors.transparent, Colors.black87],
                      ),
                    ),
                  ),
                  Positioned(
                    left: mini ? 12 : 14,
                    right: mini ? 8 : 10,
                    bottom: mini ? 10 : 12,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontFamily: 'Inter',
                                  fontSize: mini ? 17 : 20,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                artistOrUnknown(song.artist, context.l),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontFamily: 'Inter',
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: mini ? 26 : 32,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentGrid extends StatelessWidget {
  const _RecentGrid({required this.songs, required this.onTap});

  final List<Song> songs;
  final void Function(int index) onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          for (var i = 0; i < songs.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: [
                  Expanded(child: _tile(i)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: i + 1 < songs.length
                        ? _tile(i + 1)
                        : const SizedBox(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _tile(int i) {
    final s = songs[i];
    return MenuTarget(
      actions: (context) => songActions(context, s),
      child: _recentTile(i, s),
    );
  }

  Widget _recentTile(int i, Song s) {
    return RoomyInk(
      onTap: () => onTap(i),
      room: RoomyInk.card,
      borderRadius: const BorderRadius.all(Radius.circular(14)),
      child: Row(
        children: [
          SnowLedge.small(
            child: CoverArt(coverKey: s.coverKey, size: 56, radius: 8),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'Inter',
                    fontSize: 15,
                  ),
                ),
                Text(
                  artistOrUnknown(s.artist),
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
        ],
      ),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard();

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final song = context
        .select<PlayerController, (Song?, int)>((p) => (p.current, p.revision))
        .$1;
    final (playing, hasNext, mayLead) = context
        .select<PlayerController, (bool, bool, bool)>(
          (p) => (p.isPlaying, p.hasNext, p.mayLead),
        );
    final (staged, shuffle) = context.select<PlayerController, (bool, bool)>(
      (p) => (p.onStage, p.shuffle),
    );
    final duration = context.select<PlayerController, Duration>(
      (p) => p.duration,
    );
    if (song == null) return const SizedBox.shrink();

    const radius = BorderRadius.all(Radius.circular(28));
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned.fill(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: CoverArt(
                    coverKey: song.coverKey,
                    size: 200,
                    radius: 0,
                  ),
                ),
              ),
            ),
            const Positioned.fill(child: ColoredBox(color: Color(0x88000000))),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 10),
              child: Column(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => MusicPlayerPage.open(context),
                    child: Row(
                      children: [
                        CoverArt(coverKey: song.coverKey, size: 80, radius: 12),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontFamily: 'Inter',
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              SongCredit(
                                song,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  StreamBuilder<Duration>(
                    stream: player.positionStream,
                    initialData: player.position,
                    builder: (context, snap) =>
                        _TimedBar(position: snap.data!, duration: duration),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const SizedBox(width: 48),
                      const Spacer(),
                      _button(
                        Icons.fast_rewind_rounded,
                        mayLead ? player.previous : null,
                      ),
                      _button(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        player.togglePlay,
                        size: 38,
                      ),
                      _button(
                        Icons.fast_forward_rounded,
                        hasNext ? player.next : null,
                      ),
                      const Spacer(),
                      if (staged)
                        _button(
                          Icons.groups_rounded,
                          () => RoomPage.open(context),
                          size: 24,
                        )
                      else
                        _button(
                          Icons.shuffle_rounded,
                          player.toggleShuffle,
                          size: 22,
                          color: shuffle ? Colors.white : Colors.white54,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _button(
    IconData icon,
    VoidCallback? onPressed, {
    double size = 30,
    Color color = Colors.white,
  }) {
    return IconButton(
      icon: Icon(icon, size: size),
      color: color,
      disabledColor: Colors.white30,
      onPressed: onPressed,
    );
  }
}

class _TimedBar extends StatelessWidget {
  const _TimedBar({required this.position, required this.duration});

  final Duration position;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final total = duration.inMilliseconds;
    final value = total <= 0
        ? 0.0
        : (position.inMilliseconds / total).clamp(0.0, 1.0);
    const style = TextStyle(
      color: Colors.white70,
      fontFamily: 'Inter',
      fontSize: 10,
    );
    return Row(
      children: [
        Text(formatClock(position), style: style),
        const SizedBox(width: 10),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 5,
              backgroundColor: Colors.white24,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(formatClock(duration), style: style),
      ],
    );
  }
}

class _PicksShelves extends StatelessWidget {
  const _PicksShelves();

  @override
  Widget build(BuildContext context) {
    final songs = context.select<LibraryController, List<Song>>((l) => l.songs);
    final yoruOn = context.select<YoruController, bool>((y) => y.enabled);
    final genres = context.select<YoruController, List<String>>(
      (y) => y.genres,
    );
    final stats = context
        .select<LibraryController, Map<String, ListeningStats>>((l) => l.stats);
    final skipped = context.select<LibraryController, Set<String>>(
      (l) => l.skippedIds,
    );
    final now = DateTime.now();
    final usual = aroundThisHour(
      songs,
      stats: stats,
      now: now,
      skipped: skipped,
    );
    final missed = longTimeNoHear(songs, now: now, skipped: skipped);
    final picks = yoruOn
        ? yoruPicks(songs, likedGenres: genres, now: now, skipped: skipped)
        : const <Song>[];

    final l = context.l;
    YoruLines lines(DateTime at) => YoruLines(l, now: at);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (usual.isNotEmpty) ...[
          _Heading(
            context.l.homeUsualTitle,
            subtitle: context.l.homeUsualSub,
            line: yoruOn ? (at) => lines(at).usual() : null,
          ),
          _SongShelf(songs: usual),
        ],
        if (missed.isNotEmpty) ...[
          _Heading(
            context.l.homeMissedTitle,
            subtitle: context.l.homeMissedSub,
            line: yoruOn ? (at) => lines(at).missed(missed) : null,
          ),
          _SongShelf(songs: missed),
        ],
        if (picks.isNotEmpty) ...[
          _Heading(
            context.l.homeYoruPicksTitle,
            line: (at) => lines(at).picks(genres),
          ),
          _SongShelf(songs: picks),
        ],
      ],
    );
  }
}

class _SongShelf extends StatelessWidget {
  const _SongShelf({required this.songs});

  final List<Song> songs;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 116 + roomForText(context, 54),
      child: ShelfScroll(
        above: SnowLedge.room,
        child: ListView.separated(
          clipBehavior: Clip.none,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 24),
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
                  onTap: () => context.read<PlayerController>().playQueue(
                    songs,
                    startIndex: i,
                  ),
                  room: RoomyInk.card,
                  borderRadius: RoomyInk.cardRadius,
                  child: SizedBox(
                    width: 116,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SnowLedge.card(
                          child: CoverArt(
                            coverKey: s.coverKey,
                            size: 116,
                            radius: 10,
                          ),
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
    );
  }
}

class _PlaylistShelf extends StatelessWidget {
  const _PlaylistShelf();

  @override
  Widget build(BuildContext context) {
    final collections = context.watch<CollectionsController>();
    final lib = context.watch<LibraryController>();
    final favourites = lib.songsByIds(collections.favouriteIds);
    final tiles = <Widget>[
      if (favourites.isNotEmpty)
        _ShelfTile(
          title: context.l.favourites,
          coverKey: coverOf(favourites),
          onTap: (cover) => FavouritesPage.open(context, cover),
        ),
      for (final p in collections.playlists)
        MenuTarget(
          actions: (context) => playlistActions(context, p),
          child: _ShelfTile(
            title: p.name,
            coverKey: playlistCoverOf(context, p.id, lib.songsByIds(p.songIds)),
            onTap: (cover) => PlaylistPage.open(context, p.id, cover),
          ),
        ),
    ];
    if (tiles.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Heading(context.l.homeYourPlaylist),
        SizedBox(
          height: 116 + roomForText(context, 34),
          child: ShelfScroll(
            above: SnowLedge.room,
            child: ListView.separated(
              clipBehavior: Clip.none,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: tiles.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, i) => tiles[i],
            ),
          ),
        ),
      ],
    );
  }
}

class _ShelfTile extends StatelessWidget {
  const _ShelfTile({
    required this.title,
    required this.coverKey,
    required this.onTap,
  });

  final String title;
  final String coverKey;
  final ValueChanged<CoverFlight> onTap;

  @override
  Widget build(BuildContext context) {
    return CoverTakeoff(
      cover: CoverArt(coverKey: coverKey, size: 116, radius: 10),
      builder: (context, flight, cover) => Align(
        alignment: Alignment.topLeft,
        widthFactor: 1,
        child: RoomyInk(
          onTap: () => onTap(flight),
          room: RoomyInk.card,
          borderRadius: RoomyInk.cardRadius,
          child: SizedBox(
            width: 116,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SnowLedge.card(child: cover),
                const SizedBox(height: 6),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'Inter',
                    fontSize: 14,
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

class _AlbumTile extends StatelessWidget {
  const _AlbumTile({required this.album, required this.onTap});

  final Album album;
  final ValueChanged<CoverFlight> onTap;

  @override
  Widget build(BuildContext context) {
    return CoverTakeoff(
      cover: CoverArt(coverKey: album.coverKey, size: 116, radius: 10),
      builder: (context, flight, cover) => Align(
        alignment: Alignment.topLeft,
        widthFactor: 1,
        child: RoomyInk(
          onTap: () => onTap(flight),
          room: RoomyInk.card,
          borderRadius: RoomyInk.cardRadius,
          child: SizedBox(
            width: 116,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SnowLedge.card(child: cover),
                const SizedBox(height: 6),
                Text(
                  album.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'Inter',
                    fontSize: 14,
                  ),
                ),
                Text(
                  artistOrUnknown(album.artist, context.l),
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
  }
}
