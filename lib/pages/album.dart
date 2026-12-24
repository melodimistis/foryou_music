import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/format.dart';
import '../models/album.dart';
import '../models/cover_owner.dart';
import '../providers/library_controller.dart';
import '../widgets/collection_view.dart';
import '../widgets/cover_flight.dart';
import '../widgets/detail_scaffold.dart';
import '../widgets/context_menu.dart';
import '../widgets/menu_actions.dart';
import '../l10n/l10n.dart';

class AlbumPage extends StatelessWidget {
  const AlbumPage({super.key, required this.albumId, this.flight});

  final String albumId;
  final CoverFlight? flight;

  static Future<void> open(
    BuildContext context,
    Album album, [
    CoverFlight? flight,
  ]) => CoverFlight.open(
    context,
    flight,
    (_) => AlbumPage(albumId: album.id, flight: flight),
  );

  @override
  Widget build(BuildContext context) {
    final album = context.select<LibraryController, Album?>(
      (l) => l.albumById(albumId),
    );

    if (album == null) {
      return DetailScaffold(
        title: context.l.viewAlbums,
        body: Center(
          child: Text(
            context.l.albumGone,
            style: const TextStyle(color: Colors.white38, fontFamily: 'Inter'),
          ),
        ),
      );
    }

    final ids = [for (final s in album.songs) s.id];
    return DetailScaffold(
      title: context.l.viewAlbums,
      trailing: MenuButton(
        actions: (context) => [
          ...songsActions(context, ids),
          ...coverActions(context, CoverOwner.album, album.id),
        ],
      ),
      body: CollectionView(
        title: album.title,
        subtitle: artistOrUnknown(album.artist, context.l),
        meta: [
          if (album.genre.isNotEmpty) album.genre,
          if (album.year != null) '${album.year}',
        ].join(' - '),
        coverKey: album.coverKey,
        flight: flight,
        songs: album.songs,
        numberOf: (song, i) => song.trackNumber ?? i + 1,
        subtitleOf: (song) => album.artist == song.artist ? '' : song.artist,
        playOptions: (context) => albumPlayOptions(context, album),
        shuffleOptions: (context) => albumShuffleOptions(context, album),
      ),
    );
  }
}
