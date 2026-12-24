import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:provider/provider.dart';

import '../easter_eggs/easter_egg_controller.dart';
import '../easter_eggs/memories.dart';
import '../models/album.dart';
import '../models/cover_owner.dart';
import '../models/custom_covers.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../providers/collections_controller.dart';
import '../providers/custom_covers_controller.dart';
import '../providers/library_controller.dart';
import '../providers/notice_controller.dart';
import '../providers/player_controller.dart';
import '../services/album_queue.dart';
import '../services/haptics.dart';
import '../services/playlist_export.dart';
import 'add_to_playlist_sheet.dart';
import 'context_menu.dart';
import 'glass_popup.dart';
import 'note_sheet.dart';
import '../l10n/l10n.dart';

Future<void> toggleFavouriteWithNotice(BuildContext context, Song song) async {
  final collections = context.read<CollectionsController>();
  final notices = context.read<NoticeController>();
  final nowFav = !collections.isFavourite(song.id);
  final l = context.l;
  Haptics.favourite();
  await collections.setFavourite([song.id], nowFav);
  notices.show(
    nowFav
        ? l.addedToFavourites(song.title)
        : l.removedFromFavourites(song.title),
    icon: nowFav ? Icons.star_rounded : Icons.star_outline_rounded,
  );
}

List<MenuAction> queueActions(BuildContext context, List<Song> songs) {
  if (songs.every((s) => !s.available)) return const [];
  final player = context.read<PlayerController>();
  final notices = context.read<NoticeController>();
  final l = context.l;
  if (player.sharing) {
    return [_shareAction(l, () => player.addToQueue(songs))];
  }
  final what = songs.length == 1
      ? l.quotedTitle(songs.single.title)
      : l.songCount(songs.length);
  return [
    MenuAction(l.playNext, Icons.queue_play_next_rounded, () async {
      final started = !player.hasSong;
      await player.playNext(songs);
      if (!started) {
        notices.show(l.willPlayNext(what), icon: Icons.queue_play_next_rounded);
      }
    }),
    MenuAction(l.addToQueue, Icons.playlist_play_rounded, () async {
      final started = !player.hasSong;
      await player.addToQueue(songs);
      if (!started) {
        notices.show(l.addedToQueue(what), icon: Icons.playlist_play_rounded);
      }
    }),
  ];
}

MenuAction _shareAction(AppLocalizations l, Future<void> Function() share) =>
    MenuAction(l.roomShareTo, Icons.group_add_outlined, share);

MenuAction exportAction(BuildContext context, String name, List<Song> songs) {
  final notices = context.read<NoticeController>();
  final l = context.l;
  return MenuAction(l.exportM3u, Icons.ios_share_rounded, () async {
    final file = PlaylistExport.fileName(name);
    switch (await PlaylistExport.save(name, songs)) {
      case ExportResult.saved:
        notices.show(l.savedFile(file), icon: Icons.check_rounded);
      case ExportResult.failed:
        notices.show(
          l.couldNotSaveFile(file),
          icon: Icons.error_outline_rounded,
        );
      case ExportResult.empty:
      case ExportResult.cancelled:
        break;
    }
  });
}

List<MenuAction> songActions(
  BuildContext context,
  Song song, {
  VoidCallback? onDelete,
}) {
  if (song.borrowed) return const [];
  final collections = context.read<CollectionsController>();
  final fav = collections.isFavourite(song.id);
  final hasNote = collections.hasNote(song.id);
  final l = context.l;
  return [
    ...queueActions(context, [song]),
    MenuAction(
      fav ? l.unfavourite : l.favourite,
      fav ? Icons.star_rounded : Icons.star_outline_rounded,
      () => toggleFavouriteWithNotice(context, song),
    ),
    MenuAction(
      l.addToPlaylist,
      Icons.add_rounded,
      () => showAddToPlaylist(context, [song.id]),
    ),
    MenuAction(
      hasNote ? l.editNote : l.addNote,
      Icons.edit_note_rounded,
      () => editNote(context, song),
    ),
    ...coverActions(context, CoverOwner.song, song.id),
    if (onDelete != null)
      MenuAction(l.delete, Icons.delete_outline_rounded, onDelete),
  ];
}

class SongMenuButton extends StatelessWidget {
  const SongMenuButton({super.key, required this.song, this.size, this.color});

  final Song song;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final remembered = context.select<EasterEggController?, bool>(
      (eggs) => EggMemories.slotOf(eggs?.show) != null,
    );
    if (song.borrowed && !remembered) return const SizedBox.shrink();
    return MenuButton(
      size: size,
      color: color,
      actions: (context) => [
        ...songActions(context, song),
        ...EggMemories.actions(context),
      ],
    );
  }
}

List<MenuAction> songsActions(BuildContext context, List<String> songIds) {
  final collections = context.read<CollectionsController>();
  final allFav = collections.allFavourite(songIds);
  final l = context.l;
  return [
    ...queueActions(
      context,
      context.read<LibraryController>().songsByIds(songIds),
    ),
    MenuAction(
      allFav ? l.unfavourite : l.favourite,
      allFav ? Icons.star_rounded : Icons.star_outline_rounded,
      () async {
        final notices = context.read<NoticeController>();
        Haptics.favourite();
        await collections.setFavourite(songIds, !allFav);
        final what = l.songCount(songIds.length);
        notices.show(
          allFav
              ? l.removedSongsFromFavourites(what)
              : l.addedSongsToFavourites(what),
          icon: allFav ? Icons.star_outline_rounded : Icons.star_rounded,
        );
      },
    ),
    MenuAction(
      l.addToPlaylist,
      Icons.add_rounded,
      () => showAddToPlaylist(context, songIds),
    ),
  ];
}

List<MenuAction> playlistActions(
  BuildContext context,
  Playlist playlist, {
  VoidCallback? afterDelete,
}) {
  final collections = context.read<CollectionsController>();
  final songIds = context
      .read<LibraryController>()
      .songsByIds(playlist.songIds)
      .map((s) => s.id)
      .toList();
  final l = context.l;
  return [
    if (songIds.isNotEmpty)
      ...queueActions(
        context,
        context.read<LibraryController>().songsByIds(songIds),
      ),
    MenuAction(l.rename, Icons.edit_outlined, () async {
      final name = await askPlaylistName(
        context,
        title: l.renamePlaylist,
        initial: playlist.name,
        action: l.save,
      );
      if (name != null) await collections.renamePlaylist(playlist.id, name);
    }),
    if (songIds.isNotEmpty)
      MenuAction(
        l.addToPlaylist,
        Icons.add_rounded,
        () => showAddToPlaylist(context, songIds),
      ),
    if (songIds.isNotEmpty)
      exportAction(
        context,
        playlist.name,
        context.read<LibraryController>().songsByIds(songIds),
      ),
    ...coverActions(context, CoverOwner.playlist, playlist.id),
    MenuAction(l.delete, Icons.delete_outline_rounded, () async {
      final covers = context.read<CustomCoversController?>();
      if (!await confirmDeletePlaylist(context, playlist)) return;
      afterDelete?.call();
      await collections.deletePlaylist(playlist.id);
      await covers?.clear(CoverOwner.playlist, playlist.id);
    }),
  ];
}

List<MenuAction> albumPlayOptions(BuildContext context, Album album) {
  final player = context.read<PlayerController>();
  AlbumQueue all() =>
      AlbumQueue.from(context.read<LibraryController>().albums, album);
  final l = context.l;
  if (player.sharing) {
    return [_shareAction(l, () => player.playCollection(album.songs))];
  }
  return [
    MenuAction(
      l.justThisAlbum,
      Icons.play_arrow_rounded,
      () => player.playCollection(album.songs),
    ),
    MenuAction(l.allAlbums, Icons.library_music_outlined, () {
      final q = all();
      return player.playCollection(q.songs, startAmong: q.firstAlbum);
    }),
    MenuAction(l.allAlbumsRepeat, Icons.repeat_rounded, () {
      final q = all();
      return player.playCollection(
        q.songs,
        repeat: RepeatMode.all,
        startAmong: q.firstAlbum,
      );
    }),
  ];
}

List<MenuAction> albumShuffleOptions(BuildContext context, Album album) {
  final player = context.read<PlayerController>();
  AlbumQueue all() =>
      AlbumQueue.from(context.read<LibraryController>().albums, album);
  final l = context.l;
  if (player.sharing) {
    return [
      _shareAction(l, () => player.playCollection(album.songs, shuffle: true)),
    ];
  }
  return [
    MenuAction(
      l.justThisAlbum,
      Icons.shuffle_rounded,
      () => player.playCollection(album.songs, shuffle: true),
    ),
    MenuAction(l.allAlbums, Icons.library_music_outlined, () {
      final q = all();
      return player.playCollection(
        q.songs,
        shuffle: true,
        startAmong: q.firstAlbum,
      );
    }),
    MenuAction(l.allAlbumsRepeat, Icons.repeat_rounded, () {
      final q = all();
      return player.playCollection(
        q.songs,
        shuffle: true,
        repeat: RepeatMode.all,
        startAmong: q.firstAlbum,
      );
    }),
  ];
}

typedef PickedImage = ({
  String name,
  int? length,
  Future<List<int>> Function() read,
});

typedef CoverImagePicker = Future<PickedImage?> Function();

CoverImagePicker pickCoverImage = () async {
  final file = await FilePicker.pickFile(
    dialogTitle: Language.current.chooseCoverImage,
    type: FileType.image,
  );
  if (file == null) return null;
  return (name: file.name, length: await file.length(), read: file.readAsBytes);
};

List<MenuAction> coverActions(
  BuildContext context,
  CoverOwner owner,
  String id,
) {
  final covers = context.read<CustomCoversController?>();
  if (covers == null) return const [];
  final l = context.l;
  return [
    MenuAction(
      l.changeCover,
      Icons.image_outlined,
      () => changeCover(context, owner, id),
    ),
    if (covers.hasCover(owner, id))
      MenuAction(l.useOriginalCover, Icons.hide_image_outlined, () async {
        await covers.clear(owner, id);
        if (context.mounted) {
          context.read<NoticeController>().show(
            l.backToOriginalCover,
            icon: Icons.image_outlined,
          );
        }
      }),
  ];
}

Future<void> changeCover(
  BuildContext context,
  CoverOwner owner,
  String id,
) async {
  final covers = context.read<CustomCoversController>();
  final notices = context.read<NoticeController>();
  final library = context.read<LibraryController>();
  final l = context.l;
  final PickedImage? picked;
  try {
    picked = await pickCoverImage();
  } catch (e) {
    debugPrint('Could not pick a cover: $e');
    notices.show(l.couldNotOpenImages, icon: Icons.error_outline_rounded);
    return;
  }
  if (picked == null) return;
  final length = picked.length;
  if (length != null && length > CustomCoversController.maxBytes) {
    return _showCoverResult(notices, l, CoverResult.tooLarge);
  }
  final raw = await picked.read();
  final bytes = raw is Uint8List ? raw : Uint8List.fromList(raw);
  final problem = await covers.problemWith(bytes);
  if (problem != null) return _showCoverResult(notices, l, problem);

  var mode = AlbumCoverMode.allSongs;
  if (owner == CoverOwner.album) {
    final album = library.albumById(id);
    if (album != null && library.anyOwnCover(album.songs.map((s) => s.id))) {
      if (!context.mounted) return;
      final chosen = await askAlbumCoverMode(context);
      if (chosen == null) return;
      mode = chosen;
    }
  }
  final result = await covers.set(
    owner,
    id,
    bytes,
    fileName: picked.name,
    mode: mode,
  );
  _showCoverResult(notices, l, result);
}

void _showCoverResult(
  NoticeController notices,
  AppLocalizations l,
  CoverResult result,
) {
  switch (result) {
    case CoverResult.saved:
      notices.show(l.coverUpdated, icon: Icons.check_rounded);
    case CoverResult.tooLarge:
      notices.show(l.imageTooLarge, icon: Icons.error_outline_rounded);
    case CoverResult.notImage:
      notices.show(l.notAnImage, icon: Icons.error_outline_rounded);
    case CoverResult.failed:
      notices.show(l.couldNotSaveCover, icon: Icons.error_outline_rounded);
  }
}

Future<AlbumCoverMode?> askAlbumCoverMode(BuildContext context) {
  final l = context.l;
  return askChoice<AlbumCoverMode>(
    context,
    title: l.useCoverFor,
    marked: false,
    choices: [
      (
        value: AlbumCoverMode.allSongs,
        label: l.coverAllSongs,
        detail: l.coverAllSongsDetail,
      ),
      (
        value: AlbumCoverMode.missingOnly,
        label: l.coverMissingOnly,
        detail: l.coverMissingOnlyDetail,
      ),
    ],
  );
}

Future<bool> confirmDeletePlaylist(BuildContext context, Playlist playlist) =>
    confirmAction(
      context,
      title: context.l.deletePlaylistTitle(playlist.name),
      body: context.l.deletePlaylistBody,
      action: context.l.delete,
    );
