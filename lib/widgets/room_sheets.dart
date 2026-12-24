import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/format.dart';
import '../app/layout.dart';
import '../l10n/l10n.dart';
import '../models/album.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../providers/collections_controller.dart';
import '../providers/library_controller.dart';
import '../providers/room_controller.dart';
import '../providers/settings_controller.dart';
import '../services/haptics.dart';
import '../services/room/finder.dart';
import '../services/room/goods.dart';
import '../services/room/session.dart' show hostId;
import '../services/room/state.dart';
import '../services/song_search.dart';
import 'collection_view.dart' show coverOf, playlistCoverOf;
import 'cover_art.dart';
import 'glass_popup.dart';
import 'room_people.dart';
import 'song_credit.dart';
import 'faded_edges.dart';

const _quiet = TextStyle(
  color: Colors.white70,
  fontFamily: 'Inter',
  fontSize: 13,
);

const _strong = TextStyle(
  color: Colors.white,
  fontFamily: 'Inter',
  fontSize: 16,
  fontWeight: FontWeight.w500,
);

Future<void> _pane(
  BuildContext context,
  Widget Function(bool sheet) builder, {
  double width = 480,
}) => AppLayout.on(context) == AppLayout.phone
    ? showGlassSheet<void>(
        context,
        builder: (_) => _WhileInside(child: builder(true)),
      )
    : showGlassDialog<void>(
        context,
        width: width,
        builder: (_) => _WhileInside(child: builder(false)),
      );

Future<void> showShareSheet(BuildContext context) => _pane(
  context,
  (sheet) => ShareSheet(sheet: sheet),
  width: AppLayout.on(context) == AppLayout.mini ? 600 : 480,
);

Future<void> showPeopleSheet(BuildContext context) =>
    _pane(context, (sheet) => PeopleSheet(sheet: sheet, from: context));

Future<void> showMatchSheet(BuildContext context) =>
    _pane(context, (sheet) => MatchSheet(sheet: sheet));

Future<void> leaveRoom(BuildContext context) async {
  final room = context.read<RoomController>();
  final l = context.l;
  final hosting = room.hosting;
  final asks = hosting ? room.members.length > 1 : room.lineup.any(room.isMine);
  if (asks) {
    final sure = await confirmAction(
      context,
      title: hosting ? l.roomCloseTitle : l.roomLeaveTitle,
      body: hosting ? l.roomCloseBody : l.roomLeaveBody,
      action: hosting ? l.roomClose : l.roomLeave,
    );
    if (!sure) return;
  }
  await room.leave();
}

Future<void> askRoomName(BuildContext context) async {
  final settings = context.read<SettingsController>();
  final room = context.read<RoomController>();
  final name = await showGlassDialog<String>(
    context,
    builder: (context) => _LineDialog(
      title: context.l.roomMyName,
      initial: room.myName,
      action: context.l.save,
      longest: 40,
      accept: (text) => text,
    ),
  );
  if (name != null) await settings.setRoomName(name);
}

Future<RoomAddress?> askRoomAddress(BuildContext context) =>
    showGlassDialog<RoomAddress>(
      context,
      builder: (context) => _LineDialog(
        title: context.l.roomAddress,
        hint: '192.168.1.5',
        note: context.l.roomAddressBody,
        action: context.l.roomEnter,
        keyboard: TextInputType.datetime,
        longest: 24,
        accept: readAddress,
      ),
    );

class _WhileInside extends StatefulWidget {
  const _WhileInside({required this.child});

  final Widget child;

  @override
  State<_WhileInside> createState() => _WhileInsideState();
}

class _WhileInsideState extends State<_WhileInside> {
  late final RoomController _room = context.read<RoomController>();
  bool _left = false;

  @override
  void initState() {
    super.initState();
    _room.addListener(_check);
  }

  @override
  void dispose() {
    _room.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (_left || _room.inside) return;
    _left = true;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    if (route.isCurrent) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _LineDialog<T extends Object> extends StatefulWidget {
  const _LineDialog({
    required this.title,
    required this.action,
    required this.longest,
    required this.accept,
    this.initial = '',
    this.hint,
    this.note,
    this.keyboard,
  });

  final String title;
  final String action;
  final int longest;
  final T? Function(String text) accept;
  final String initial;
  final String? hint;
  final String? note;
  final TextInputType? keyboard;

  @override
  State<_LineDialog<T>> createState() => _LineDialogState<T>();
}

class _LineDialogState<T extends Object> extends State<_LineDialog<T>> {
  late final _text = TextEditingController(text: widget.initial);
  bool _wrong = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final value = widget.accept(_text.text);
    if (value == null) return setState(() => _wrong = true);
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    return GlassPopup(
      title: widget.title,
      oneLine: note == null,
      primary: (label: widget.action, onPressed: _done),
      secondary: (
        label: context.l.cancel,
        onPressed: () => Navigator.of(context).pop(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (note != null) ...[
            Text(note, style: _quiet.copyWith(fontSize: 14, height: 1.45)),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: _text,
            autofocus: true,
            maxLength: widget.longest,
            keyboardType: widget.keyboard,
            textCapitalization: widget.keyboard == null
                ? TextCapitalization.words
                : TextCapitalization.none,
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: const TextStyle(color: Colors.white38),
              counterText: '',
              errorText: _wrong ? context.l.roomUnreachable : null,
            ),
            onChanged: (_) {
              if (_wrong) setState(() => _wrong = false);
            },
            onSubmitted: (_) => _done(),
          ),
        ],
      ),
    );
  }
}

enum ShareShelf {
  songs,
  albums,
  playlists;

  String label(AppLocalizations l) => switch (this) {
    songs => l.viewSongs,
    albums => l.viewAlbums,
    playlists => l.viewPlaylists,
  };

  String empty(AppLocalizations l) => switch (this) {
    songs => l.roomEmptyTitle,
    albums => l.noAlbumYet,
    playlists => l.noSongsHereYet,
  };
}

class ShareSheet extends StatefulWidget {
  const ShareSheet({super.key, required this.sheet});

  final bool sheet;

  static int _latest(int played, int before, String title, String other) {
    final order = before.compareTo(played);
    return order != 0
        ? order
        : title.toLowerCase().compareTo(other.toLowerCase());
  }

  static List<Song> newestFirst(Iterable<Song> songs) =>
      songs.where(RoomPacker.canShare).toList()..sort(
        (a, b) =>
            _latest(a.lastPlayedMs ?? 0, b.lastPlayedMs ?? 0, a.title, b.title),
      );

  static List<Album> newestAlbums(Iterable<Album> albums) {
    final played = {
      for (final album in albums)
        if (album.songs.any(RoomPacker.canShare))
          album: album.songs.fold(
            0,
            (last, song) => math.max(last, song.lastPlayedMs ?? 0),
          ),
    };
    return played.keys.toList()
      ..sort((a, b) => _latest(played[a]!, played[b]!, a.title, b.title));
  }

  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

typedef _SharedList = ({Playlist? list, List<Song> songs});

class _ShareSheetState extends State<ShareSheet> {
  late final _library = context.read<LibraryController>();
  late final _songs = ShareSheet.newestFirst(_library.songs);
  late final _albums = ShareSheet.newestAlbums(_library.albums);
  late final _lists = _allLists(context.read<CollectionsController>());
  ShareShelf _shelf = ShareShelf.songs;
  String _query = '';

  static List<Song> _shareable(Iterable<Song> songs) =>
      songs.where(RoomPacker.canShare).toList();

  List<_SharedList> _allLists(CollectionsController collections) => [
    for (final list in [null, ...collections.playlists])
      if (_shareable(
            _library.songsByIds(list?.songIds ?? collections.favouriteIds),
          )
          case final songs when songs.isNotEmpty)
        (list: list, songs: songs),
  ];

  (int, IndexedWidgetBuilder) _rows(AppLocalizations l) {
    final all = _query.isEmpty;
    switch (_shelf) {
      case ShareShelf.songs:
        final songs = all ? _songs : searchSongs(_songs, _query);
        return (
          songs.length,
          (_, i) => ShareRow(key: ValueKey(songs[i].id), song: songs[i]),
        );
      case ShareShelf.albums:
        final albums = all ? _albums : searchAlbums(_albums, _query, limit: 50);
        return (
          albums.length,
          (_, i) => ShareSetRow(
            key: ValueKey(albums[i].id),
            title: albums[i].title,
            by: artistOrUnknown(albums[i].artist, l),
            coverKey: albums[i].coverKey.isEmpty
                ? coverOf(albums[i].songs)
                : albums[i].coverKey,
            songs: _shareable(albums[i].songs),
          ),
        );
      case ShareShelf.playlists:
        String name(_SharedList set) => set.list?.name ?? l.favourites;
        final lists = all ? _lists : rankByText(_lists, _query, primary: name);
        return (
          lists.length,
          (context, i) {
            final (:list, :songs) = lists[i];
            return ShareSetRow(
              key: ValueKey(list?.id),
              title: name(lists[i]),
              coverKey: list == null
                  ? coverOf(songs)
                  : playlistCoverOf(context, list.id, songs),
              songs: songs,
            );
          },
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final height = MediaQuery.sizeOf(context).height;
    final mini = AppLayout.on(context) == AppLayout.mini;
    final (count, row) = _rows(l);
    final search = TextField(
      onChanged: (text) => setState(() => _query = text.trim()),
      textInputAction: TextInputAction.search,
      style: const TextStyle(
        color: Colors.white,
        fontFamily: 'Inter',
        fontSize: 15,
      ),
      decoration: InputDecoration(
        filled: true,
        isDense: true,
        fillColor: Colors.white10,
        hintText: l.roomSearch,
        hintMaxLines: 1,
        hintStyle: const TextStyle(color: Colors.white70),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: Colors.white70,
          size: 20,
        ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(22)),
          borderSide: BorderSide.none,
        ),
      ),
    );
    final tabs = [
      for (final shelf in ShareShelf.values)
        _ShelfTab(
          label: shelf.label(l),
          chosen: shelf == _shelf,
          onTap: () => setState(() => _shelf = shelf),
        ),
    ];
    return GlassPopup(
      sheet: widget.sheet,
      flush: true,
      scroll: false,
      title: l.roomShare,
      caption: l.roomShareBody,
      child: SizedBox(
        height: (height * 0.62).clamp(200, 640).toDouble(),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: mini
                  ? Row(
                      children: [
                        Expanded(child: search),
                        for (final tab in tabs)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: tab,
                          ),
                      ],
                    )
                  : Column(
                      children: [
                        search,
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            for (final (i, tab) in tabs.indexed) ...[
                              if (i > 0) const SizedBox(width: 8),
                              Expanded(child: tab),
                            ],
                          ],
                        ),
                      ],
                    ),
            ),
            Expanded(
              child: count == 0
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          _query.isEmpty
                              ? _shelf.empty(l)
                              : l.searchNothingFound(_query),
                          textAlign: TextAlign.center,
                          style: _quiet,
                        ),
                      ),
                    )
                  : ScrollFade(
                      child: ListView.builder(
                        key: ValueKey(_shelf),
                        padding: const EdgeInsets.only(
                          left: 12,
                          right: 12,
                          bottom: GlassPopup.listEnd,
                        ),
                        itemCount: count,
                        itemBuilder: row,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShelfTab extends StatelessWidget {
  const _ShelfTab({
    required this.label,
    required this.chosen,
    required this.onTap,
  });

  static const _shape = StadiumBorder();

  final String label;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: chosen,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      constraints: const BoxConstraints(minHeight: 36),
      decoration: ShapeDecoration(
        shape: _shape,
        color: chosen ? Colors.white : Colors.white10,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: _shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: chosen ? Colors.black : Colors.white,
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: chosen ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class ShareRow extends StatelessWidget {
  const ShareRow({super.key, required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) => _ShareTap(
    songs: [song],
    builder: (onTap, mark) =>
        RoomSongRow(song: song, credited: false, onTap: onTap, end: mark),
  );
}

class ShareSetRow extends StatelessWidget {
  const ShareSetRow({
    super.key,
    required this.title,
    required this.coverKey,
    required this.songs,
    this.by = '',
  });

  final String title;
  final String by;
  final String coverKey;
  final List<Song> songs;

  @override
  Widget build(BuildContext context) {
    final count = context.l.songCount(songs.length);
    return _ShareTap(
      songs: songs,
      builder: (onTap, mark) => RoomRow(
        coverKey: coverKey,
        title: title,
        onTap: onTap,
        end: mark,
        detail: Text(
          by.isEmpty ? count : '$by · $count',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _quiet,
        ),
      ),
    );
  }
}

class _ShareTap extends StatelessWidget {
  const _ShareTap({required this.songs, required this.builder});

  final List<Song> songs;
  final Widget Function(VoidCallback onTap, Widget mark) builder;

  @override
  Widget build(BuildContext context) {
    final held = context.select<RoomController, bool>(
      (room) => room.holdsAll(songs),
    );
    return builder(
      () {
        final room = context.read<RoomController>();
        Haptics.tick();
        if (held) return room.takeBack(songs);
        unawaited(room.share(songs, quiet: true));
      },
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: 0.8, end: 1.0).animate(animation),
            child: child,
          ),
        ),
        child: Icon(
          held ? Icons.check_rounded : Icons.add_rounded,
          key: ValueKey(held),
          color: held ? Colors.white : Colors.white70,
          semanticLabel: held ? context.l.roomAlready : context.l.roomShareTo,
        ),
      ),
    );
  }
}

class RoomSongRow extends StatelessWidget {
  const RoomSongRow({
    super.key,
    required this.song,
    this.credited = true,
    this.onTap,
    this.end,
  });

  final Song song;
  final bool credited;
  final VoidCallback? onTap;
  final Widget? end;

  @override
  Widget build(BuildContext context) => RoomRow(
    coverKey: song.coverKey,
    title: song.title,
    onTap: onTap,
    end: end,
    detail: credited
        ? SongCredit(song, style: _quiet)
        : Text(
            artistOrUnknown(song.artist, context.l),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _quiet,
          ),
  );
}

class RoomRow extends StatelessWidget {
  const RoomRow({
    super.key,
    required this.coverKey,
    required this.title,
    required this.detail,
    this.onTap,
    this.end,
  });

  static const height = 58.0;

  final String coverKey;
  final String title;
  final Widget detail;
  final VoidCallback? onTap;
  final Widget? end;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: height),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            CoverArt(coverKey: coverKey, size: 44, radius: 8),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _strong.copyWith(fontWeight: FontWeight.w400),
                  ),
                  const SizedBox(height: 1),
                  detail,
                ],
              ),
            ),
            if (end case final end?) ...[const SizedBox(width: 12), end],
          ],
        ),
      ),
    ),
  );
}

class PeopleSheet extends StatefulWidget {
  const PeopleSheet({super.key, required this.sheet, required this.from});

  final bool sheet;
  final BuildContext from;

  @override
  State<PeopleSheet> createState() => _PeopleSheetState();
}

class _PeopleSheetState extends State<PeopleSheet> {
  late final Future<List<String>> _addresses = context
      .read<RoomController>()
      .addresses();

  Future<void> _remove(RoomMember member) async {
    final room = context.read<RoomController>();
    final l = context.l;
    final sure = await confirmAction(
      context,
      title: l.roomRemoveTitle(member.name),
      body: l.roomRemoveBody,
      action: l.roomRemove,
    );
    if (sure) room.remove(member.id);
  }

  void _then(Future<void> Function(BuildContext context) next) {
    final from = widget.from;
    Navigator.of(context).pop();
    if (from.mounted) unawaited(next(from));
  }

  Widget _person(RoomController room, RoomMember member) {
    final l = context.l;
    final opener = member.id == hostId;
    final mine = member.id == room.me;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 6, 12, 6),
      child: Row(
        children: [
          RoomSeat(member.name, size: 40, away: member.away),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mine ? '${member.name} (${l.roomYou})' : member.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _strong,
                ),
                if (opener) Text(l.roomOpener, style: _quiet),
              ],
            ),
          ),
          if (room.hosting && !mine)
            IconButton(
              tooltip: l.roomRemove,
              icon: const Icon(
                Icons.person_remove_outlined,
                color: Colors.white70,
                size: 22,
              ),
              onPressed: () => _remove(member),
            )
          else
            const SizedBox(height: 48),
        ],
      ),
    );
  }

  Widget _action(
    IconData icon,
    String title,
    VoidCallback? onTap, [
    String? detail,
  ]) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Icon(icon, color: Colors.white70, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: _strong),
                if (detail != null) Text(detail, style: _quiet),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final room = context.watch<RoomController>();
    final l = context.l;
    return GlassPopup(
      sheet: widget.sheet,
      flush: true,
      title: l.roomPeopleTitle,
      caption: l.roomPeopleHere(room.members.length),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          for (final member in room.members) _person(room, member),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Divider(height: 1, color: Colors.white12),
          ),
          if (room.hosting)
            FutureBuilder<List<String>>(
              future: _addresses,
              builder: (context, snap) {
                final found = snap.data ?? const [];
                if (found.isEmpty) return const SizedBox.shrink();
                return _action(
                  Icons.lan_outlined,
                  l.roomAddress,
                  null,
                  found.take(3).join('\n'),
                );
              },
            ),
          _action(Icons.tune_rounded, l.roomMatch, () => _then(showMatchSheet)),
          _action(
            Icons.logout_rounded,
            room.hosting ? l.roomClose : l.roomLeave,
            () => _then(leaveRoom),
          ),
        ],
      ),
    );
  }
}

class MatchSheet extends StatefulWidget {
  const MatchSheet({super.key, required this.sheet});

  static const step = 10;

  final bool sheet;

  @override
  State<MatchSheet> createState() => _MatchSheetState();
}

class _MatchSheetState extends State<MatchSheet> {
  late int _trim = context.read<SettingsController>().roomTrim;

  void _keep(int trim) {
    const most = SettingsController.maxRoomTrim;
    setState(() => _trim = trim.clamp(-most, most));
    unawaited(context.read<SettingsController>().setRoomTrim(_trim));
  }

  Widget _nudge(IconData icon, int by) => IconButton(
    tooltip: '${by > 0 ? '+' : ''}$by ms',
    icon: Icon(icon, color: Colors.white),
    onPressed: () {
      Haptics.tick();
      _keep(_trim + by);
    },
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    const most = SettingsController.maxRoomTrim;
    final drift = context.read<RoomController>().drift;
    return GlassPopup(
      sheet: widget.sheet,
      title: l.roomMatch,
      secondary: (label: l.reset, onPressed: () => _keep(0)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.roomMatchBody,
            style: _quiet.copyWith(fontSize: 15, height: 1.45),
          ),
          const SizedBox(height: 18),
          Text(
            '${_trim > 0 ? '+' : ''}$_trim ms',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontFamily: 'Inter',
              fontSize: 28,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Row(
            children: [
              _nudge(Icons.remove_rounded, -MatchSheet.step),
              Expanded(
                child: Slider(
                  min: -most.toDouble(),
                  max: most.toDouble(),
                  divisions: most * 2 ~/ MatchSheet.step,
                  value: _trim.toDouble(),
                  inactiveColor: Colors.white24,
                  onChanged: (v) => setState(() => _trim = v.round()),
                  onChangeEnd: (v) => _keep(v.round()),
                ),
              ),
              _nudge(Icons.add_rounded, MatchSheet.step),
            ],
          ),
          if (drift != null)
            ValueListenableBuilder<int?>(
              valueListenable: drift,
              builder: (context, off, _) => Text(
                off == null ? '' : l.roomMatchNow((off / 1000).round().abs()),
                textAlign: TextAlign.center,
                style: _quiet.copyWith(color: Colors.white54),
              ),
            ),
        ],
      ),
    );
  }
}
