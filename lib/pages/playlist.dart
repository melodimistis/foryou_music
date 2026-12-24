import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/playlist.dart';
import '../models/song.dart';
import '../providers/collections_controller.dart';
import '../providers/library_controller.dart';
import '../providers/notice_controller.dart';
import '../widgets/collection_view.dart';
import '../widgets/context_menu.dart';
import '../widgets/cover_flight.dart';
import '../widgets/detail_scaffold.dart';
import '../widgets/menu_actions.dart';
import '../l10n/l10n.dart';
import '../providers/yoru_controller.dart';
import '../services/yoru_lines.dart';

class PlaylistPage extends StatelessWidget {
  const PlaylistPage({super.key, required this.playlistId, this.flight});

  final String playlistId;
  final CoverFlight? flight;

  static Future<void> open(
    BuildContext context,
    String playlistId, [
    CoverFlight? flight,
  ]) => CoverFlight.open(
    context,
    flight,
    (_) => PlaylistPage(playlistId: playlistId, flight: flight),
  );

  @override
  Widget build(BuildContext context) {
    final playlist = context.watch<CollectionsController>().playlistById(
      playlistId,
    );
    final lib = context.watch<LibraryController>();

    if (playlist == null) {
      return DetailScaffold(
        title: context.l.viewPlaylists,
        body: Center(
          child: Text(
            context.l.playlistGone,
            style: const TextStyle(color: Colors.white38, fontFamily: 'Inter'),
          ),
        ),
      );
    }

    final songs = lib.songsByIds(playlist.songIds);
    return DetailScaffold(
      title: context.l.viewPlaylists,
      trailing: MenuButton(
        actions: (context) => playlistActions(
          context,
          playlist,
          afterDelete: () => Navigator.of(context).pop(),
        ),
      ),
      body: CollectionView(
        title: playlist.name,
        subtitle: artistsSummary(songs),
        coverKey: playlistCoverOf(context, playlist.id, songs),
        flight: flight,
        songs: songs,
        emptyMessage: context.l.playlistEmptyHint,
        onRemove: (song, _) => _remove(context, playlist, song),
      ),
    );
  }

  Future<void> _remove(BuildContext context, Playlist p, Song song) async {
    final collections = context.read<CollectionsController>();
    final notices = context.read<NoticeController>();
    final before = List<String>.of(p.songIds);
    final l = context.l;
    await collections.removeFromPlaylist(p.id, song.id);
    notices.show(
      l.removedTitle(song.title),
      icon: Icons.delete_outline_rounded,
      actionLabel: l.undo,
      onAction: () => collections.setPlaylistSongs(p.id, before),
    );
  }
}

class FavouritesPage extends StatelessWidget {
  const FavouritesPage({super.key, this.flight});

  final CoverFlight? flight;

  static Future<void> open(BuildContext context, [CoverFlight? flight]) =>
      CoverFlight.open(context, flight, (_) => FavouritesPage(flight: flight));

  @override
  Widget build(BuildContext context) {
    final ids = context.select<CollectionsController, List<String>>(
      (c) => c.favouriteIds,
    );
    final songs = context.watch<LibraryController>().songsByIds(ids);
    final yoruOn = context.select<YoruController, bool>((y) => y.enabled);

    return DetailScaffold(
      title: context.l.favouriteTitle,
      trailing: songs.isEmpty
          ? null
          : MenuButton(
              actions: (context) => [
                ...queueActions(context, songs),
                exportAction(context, context.l.favourites, songs),
              ],
            ),
      body: CollectionView(
        title: context.l.favourites,
        subtitle: context.l.favouritesSubtitle,
        subtitleLine: yoruOn
            ? (now) => YoruLines(context.l, now: now).favourites(songs)
            : null,
        flight: flight,
        songs: songs,
        showFavourite: false,
        emptyMessage: context.l.favouritesEmptyHint,
        onRemove: (song, _) => _remove(context, song),
      ),
    );
  }

  Future<void> _remove(BuildContext context, Song song) async {
    final collections = context.read<CollectionsController>();
    final notices = context.read<NoticeController>();
    final l = context.l;
    await collections.setFavourite([song.id], false);
    notices.show(
      l.removedFromFavourites(song.title),
      icon: Icons.delete_outline_rounded,
      actionLabel: l.undo,
      onAction: () => collections.setFavourite([song.id], true),
    );
  }
}
