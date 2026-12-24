import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../app/format.dart';
import '../app/layout.dart';
import '../app/motion.dart';
import '../app/theme.dart';
import '../models/album.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../providers/collections_controller.dart';
import '../providers/library_controller.dart';
import '../providers/player_controller.dart';
import '../providers/yoru_controller.dart';
import '../widgets/add_to_playlist_sheet.dart';
import '../widgets/collection_grid.dart';
import '../widgets/collection_view.dart';
import '../widgets/fast_scroll_list.dart';
import '../widgets/media_row.dart';
import '../widgets/page_swap.dart';
import '../widgets/song_swipe.dart';
import '../widgets/menu_actions.dart';
import '../widgets/context_menu.dart';
import '../widgets/yoru_avatar.dart';
import 'album.dart';
import 'artist.dart';
import 'playlist.dart';
import 'settings/storage.dart';
import '../widgets/tips.dart';
import '../l10n/l10n.dart';
import '../services/yoru_lines.dart';
import '../widgets/yoru_typing.dart';
import '../widgets/rounded_ink.dart';

enum LibraryView {
  songs(Icons.music_note_rounded),
  albums(Icons.album_outlined),
  artists(Icons.mic_none_rounded),
  playlists(Icons.queue_music_rounded);

  const LibraryView(this.icon);

  final IconData icon;

  String label(AppLocalizations l) => switch (this) {
    songs => l.viewSongs,
    albums => l.viewAlbums,
    artists => l.viewArtists,
    playlists => l.viewPlaylists,
  };

  String yoruLine(
    YoruLines lines,
    LibraryController library,
    CollectionsController collections,
  ) => switch (this) {
    songs => lines.songs(library.songs),
    albums => lines.albums(library.albums),
    artists => lines.artists(library.artists),
    playlists => lines.playlists(
      collections.playlists,
      favourites: library.songsByIds(collections.favouriteIds),
    ),
  };
}

class LibrariesPage extends StatefulWidget {
  const LibrariesPage({super.key, required this.view});

  final ValueNotifier<LibraryView?> view;

  @override
  State<LibrariesPage> createState() => _LibrariesPageState();
}

class _LibrariesPageState extends State<LibrariesPage>
    with SingleTickerProviderStateMixin {
  static final _motion = motionSlots[ScreenMotion.detail]!;

  late final AnimationController _open;
  late final Eased _eased;
  late final Widget _hub = _Hub(onOpen: _show);
  late Widget? _list = _listOf(widget.view.value);

  @override
  void initState() {
    super.initState();
    _open = AnimationController(
      vsync: this,
      duration: _motion.duration,
      reverseDuration: _motion.reverseDuration,
      value: widget.view.value == null ? 0 : 1,
    )..addStatusListener((_) => setState(() {}));
    _eased = Eased(_open);
    widget.view.addListener(_go);
  }

  @override
  void didUpdateWidget(LibrariesPage old) {
    super.didUpdateWidget(old);
    if (old.view == widget.view) return;
    old.view.removeListener(_go);
    widget.view.addListener(_go);
    _go();
  }

  void _show(LibraryView? view) => widget.view.value = view;

  Widget? _listOf(LibraryView? view) => view == null
      ? null
      : ColoredBox(
          color: AppColors.background,
          child: _LibraryList(
            view: view,
            onSelect: _show,
            onBack: () => _show(null),
          ),
        );

  void _go() {
    final view = widget.view.value;
    setState(() => _list = _listOf(view) ?? _list);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still || !PageSwap.seenNow(context)) {
      _open.value = view == null ? 0 : 1;
    } else {
      view == null ? _open.reverse() : _open.forward();
    }
  }

  @override
  void dispose() {
    widget.view.removeListener(_go);
    _eased.dispose();
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onHub = widget.view.value == null;
    final list = _list;
    return Stack(
      fit: StackFit.expand,
      children: [
        Visibility(
          visible: !_open.isCompleted,
          maintainState: true,
          child: IgnorePointer(
            ignoring: !onHub,
            child: _motion.covered(_eased, _hub),
          ),
        ),
        if (list != null && !_open.isDismissed)
          IgnorePointer(ignoring: onHub, child: _motion.enter(_eased, list)),
      ],
    );
  }
}

enum _AlbumSort { name, artist, year, added }

enum _PlaylistSort { yours, name, updated }

class _Sorts {
  _Sorts._();

  static final albums = ValueNotifier(_AlbumSort.name);
  static final playlists = ValueNotifier(_PlaylistSort.yours);
}

int _addedOf(Album a) =>
    a.songs.fold(0, (m, s) => s.addedMs > m ? s.addedMs : m);

Future<void> _newPlaylist(BuildContext context) async {
  final collections = context.read<CollectionsController>();
  final name = await askPlaylistName(context);
  if (name == null || name.trim().isEmpty) return;
  final p = await collections.createPlaylist(name);
  if (context.mounted) await PlaylistPage.open(context, p.id);
}

class _Hub extends StatelessWidget {
  const _Hub({required this.onOpen});

  final ValueChanged<LibraryView> onOpen;

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryController>();
    final mq = MediaQuery.paddingOf(context);

    if (lib.isEmpty) {
      return Padding(
        padding: EdgeInsets.only(top: mq.top, bottom: mq.bottom),
        child: _EmptyState(
          lib.isScanning ? context.l.scanningMusic : context.l.noSongsYet,
          action: lib.isScanning
              ? null
              : FilledButton.icon(
                  onPressed: () => pushMotion(
                    context,
                    ScreenMotion.settings,
                    (_) => const StoragePage(),
                  ),
                  icon: const Icon(Icons.folder_open_rounded),
                  label: Text(context.l.openStorage),
                ),
        ),
      );
    }

    final collections = context.watch<CollectionsController?>();
    final playlists = collections?.playlists ?? const <Playlist>[];
    final playlistMs = playlists.fold(
      0,
      (sum, p) =>
          sum + lib.songsByIds(p.songIds).fold(0, (t, s) => t + s.durationMs),
    );
    final favourites = lib.songsByIds(collections?.favouriteIds ?? const []);
    final artists = lib.artists;
    final recent = lib.recentlyAdded;

    final shortcuts = <(IconData, String, VoidCallback)>[
      (
        Icons.star_rounded,
        context.l.favourites,
        () => FavouritesPage.open(context),
      ),
      for (final v in LibraryView.values)
        (v.icon, v.label(context.l), () => onOpen(v)),
      (Icons.add_rounded, context.l.newPlaylist, () => _newPlaylist(context)),
    ];

    final above = AppLayout.on(context) == AppLayout.mini ? 8.0 : 24.0;
    return ListView(
      padding: EdgeInsets.fromLTRB(24, mq.top + above, 24, mq.bottom + 24),
      children: [
        Text(
          context.l.librariesHeading,
          style: const TextStyle(
            color: Colors.white,
            fontFamily: 'Inter',
            fontSize: 24,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          context.l.librariesSubheading,
          style: const TextStyle(
            color: Colors.white70,
            fontFamily: 'Inter',
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, c) {
            final columns = c.maxWidth >= 640 ? 6 : 3;
            final width = c.maxWidth / columns;
            return Wrap(
              children: [
                for (final (icon, label, onTap) in shortcuts)
                  SizedBox(
                    width: width,
                    child: _HubEntry(icon: icon, label: label, onTap: onTap),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        ShelfHeading(
          icon: Icons.queue_music_rounded,
          title: context.l.viewPlaylists,
          subtitle: [
            context.l.playlistCount(playlists.length),
            if (playlistMs > 0) formatLength(playlistMs, context.l),
          ].join(' · '),
          onMore: () => onOpen(LibraryView.playlists),
        ),
        const SizedBox(height: 12),
        Shelf(
          itemCount: playlists.length + 1,
          itemBuilder: (context, i, size) {
            if (i == 0) {
              return CollectionCard(
                title: context.l.favourites,
                subtitle: context.l.songCount(favourites.length),
                coverKey: coverOf(favourites),
                size: size,
                onTap: (cover) => FavouritesPage.open(context, cover),
              );
            }
            final p = playlists[i - 1];
            final songs = lib.songsByIds(p.songIds);
            return MenuTarget(
              actions: (context) => playlistActions(context, p),
              child: CollectionCard(
                title: p.name,
                subtitle: context.l.songCount(songs.length),
                coverKey: playlistCoverOf(context, p.id, songs),
                size: size,
                onTap: (cover) => PlaylistPage.open(context, p.id, cover),
              ),
            );
          },
        ),
        if (artists.isNotEmpty) ...[
          const SizedBox(height: 22),
          ShelfHeading(
            icon: Icons.mic_none_rounded,
            title: context.l.viewArtists,
            subtitle: context.l.artistCount(artists.length),
            onMore: () => onOpen(LibraryView.artists),
          ),
          const SizedBox(height: 12),
          Shelf(
            size: 112,
            extraHeight: 34,
            itemCount: math.min(artists.length, _shelfLimit),
            itemBuilder: (context, i, size) {
              final a = artists[i];
              return MenuTarget(
                actions: (context) =>
                    songsActions(context, [for (final s in a.songs) s.id]),
                child: CollectionCard(
                  title: a.name,
                  subtitle: '',
                  coverKey: a.coverKey,
                  size: size,
                  circle: true,
                  centered: true,
                  onTap: (_) => ArtistPage.open(context, a),
                ),
              );
            },
          ),
        ],
        if (recent.isNotEmpty) ...[
          const SizedBox(height: 22),
          ShelfHeading(
            icon: Icons.schedule_rounded,
            title: context.l.recentlyAddedShelf,
            subtitle: context.l.albumCount(recent.length),
            onMore: () {
              _Sorts.albums.value = _AlbumSort.added;
              onOpen(LibraryView.albums);
            },
          ),
          const SizedBox(height: 12),
          Shelf(
            itemCount: recent.length,
            itemBuilder: (context, i, size) =>
                _AlbumCard(album: recent[i], size: size),
          ),
        ],
      ],
    );
  }
}

const _shelfLimit = 20;

class _HubEntry extends StatelessWidget {
  const _HubEntry({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return RoomyInk(
      onTap: onTap,
      room: const EdgeInsets.symmetric(horizontal: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album, required this.size});

  final Album album;
  final double size;

  @override
  Widget build(BuildContext context) {
    return MenuTarget(
      actions: (context) =>
          songsActions(context, [for (final s in album.songs) s.id]),
      child: CollectionCard(
        title: album.title,
        subtitle: artistOrUnknown(album.artist, context.l),
        coverKey: album.coverKey,
        size: size,
        onTap: (cover) => AlbumPage.open(context, album, cover),
      ),
    );
  }
}

class _CardRows extends StatelessWidget {
  const _CardRows({
    required this.count,
    required this.labelOf,
    required this.cardOf,
  });

  final int count;
  final String Function(int index) labelOf;
  final Widget Function(BuildContext context, int index, double size) cardOf;

  @override
  Widget build(BuildContext context) {
    final padding = _listPadding(context);
    return LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth - padding.horizontal - 16;
        final columns = CardGrid.columnsFor(
          width,
          target: AppLayout.on(context) == AppLayout.mini
              ? CardGrid.miniTarget
              : CardGrid.target,
        );
        final size = CardGrid.sizeFor(width, columns);
        final rows = (count / columns).ceil();
        return FastScrollList(
          under: _underHeader(context),
          padding: padding,
          itemCount: rows,
          labelOf: (i) => labelOf(i * columns),
          itemBuilder: (context, i) {
            final from = i * columns;
            return Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, CardGrid.runGap),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var j = from; j < from + columns; j++) ...[
                    if (j > from) const SizedBox(width: CardGrid.gap),
                    if (j < count)
                      cardOf(context, j, size)
                    else
                      SizedBox(width: size),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

List<SortChoice<_AlbumSort>> _albumSorts(AppLocalizations l) => [
  SortChoice(_AlbumSort.name, l.sortName),
  SortChoice(_AlbumSort.artist, l.sortArtist),
  SortChoice(_AlbumSort.year, l.sortYear),
  SortChoice(_AlbumSort.added, l.sortRecentlyAdded),
];

List<SortChoice<_PlaylistSort>> _playlistSorts(AppLocalizations l) => [
  SortChoice(_PlaylistSort.yours, l.sortYourOrder),
  SortChoice(_PlaylistSort.name, l.sortName),
  SortChoice(_PlaylistSort.updated, l.sortRecentlyUpdated),
];

List<MenuAction> _viewActions(
  BuildContext context,
  LibraryView view,
  Offset anchor,
) {
  void shuffleAll() => context.read<PlayerController>().playCollection(
    context.read<LibraryController>().songs,
    shuffle: true,
  );
  final l = context.l;
  final shuffle = MenuAction(l.shuffleAll, Icons.shuffle_rounded, shuffleAll);
  return switch (view) {
    LibraryView.songs || LibraryView.artists => [shuffle],
    LibraryView.albums => [
      sortAction(
        context,
        value: _Sorts.albums.value,
        choices: _albumSorts(l),
        onChanged: (v) => _Sorts.albums.value = v,
        anchor: anchor,
      ),
      shuffle,
    ],
    LibraryView.playlists => [
      sortAction(
        context,
        value: _Sorts.playlists.value,
        choices: _playlistSorts(l),
        onChanged: (v) => _Sorts.playlists.value = v,
        anchor: anchor,
      ),
      MenuAction(l.newPlaylist, Icons.add_rounded, () => _newPlaylist(context)),
    ],
  };
}

class _LibraryList extends StatefulWidget {
  const _LibraryList({
    required this.view,
    required this.onSelect,
    required this.onBack,
  });

  final LibraryView view;
  final ValueChanged<LibraryView> onSelect;
  final VoidCallback onBack;

  @override
  State<_LibraryList> createState() => _LibraryListState();
}

class _LibraryListState extends State<_LibraryList> {
  bool _chipsVisible = true;
  double _scrollAccum = 0;
  double _headerHeight = 0;
  static const _hideAfter = 24.0;
  static const _showAfter = 8.0;

  @override
  void didUpdateWidget(_LibraryList old) {
    super.didUpdateWidget(old);
    if (old.view != widget.view) {
      _scrollAccum = 0;
      _chipsVisible = true;
    }
  }

  void _setChips(bool visible) {
    if (_chipsVisible != visible) setState(() => _chipsVisible = visible);
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n is! ScrollUpdateNotification) {
      return false;
    }
    if (n.metrics.pixels <= 0) {
      _scrollAccum = 0;
      _setChips(true);
      return false;
    }
    final delta = n.scrollDelta ?? 0;
    if ((delta > 0 && _scrollAccum < 0) || (delta < 0 && _scrollAccum > 0)) {
      _scrollAccum = 0;
    }
    _scrollAccum += delta;
    if (_scrollAccum > _hideAfter) {
      _setChips(false);
    } else if (_scrollAccum < -_showAfter) {
      _setChips(true);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      PageSwap<LibraryView>(value: widget.view, builder: _page);

  Widget _page(BuildContext context, LibraryView view, Animation<double> seen) {
    final topInset = MediaQuery.paddingOf(context).top;
    final layout = AppLayout.on(context);
    final wide = layout == AppLayout.desktop;
    final mini = layout == AppLayout.mini;
    final visible = wide || _chipsVisible;
    final yoruOn = context.select<YoruController, bool>((y) => y.enabled);

    final header = ColoredBox(
      color: AppColors.background,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, mini ? 0 : 10, 8, mini ? 6 : 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: context.l.back,
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  onPressed: widget.onBack,
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FadeTransition(
                      opacity: seen,
                      child: _ViewTitle(
                        view: view,
                        onSelect: wide ? null : widget.onSelect,
                      ),
                    ),
                  ),
                ),
                Builder(
                  builder: (context) => IconButton(
                    tooltip: context.l.more,
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: Colors.white,
                    ),
                    onPressed: () {
                      final box = context.findRenderObject()! as RenderBox;
                      final anchor = box.localToGlobal(
                        box.size.bottomCenter(Offset.zero),
                      );
                      showContextMenu(
                        context,
                        anchor,
                        _viewActions(context, view, anchor),
                      );
                    },
                  ),
                ),
              ],
            ),
            if (yoruOn)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                child: FadeTransition(
                  opacity: seen,
                  child: QuarterBuilder(
                    key: ValueKey(view),
                    builder: (context, now) => TypingText(
                      view.yoruLine(
                        YoruLines(context.l, now: now),
                        context.watch<LibraryController>(),
                        context.watch<CollectionsController>(),
                      ),
                      key: const ValueKey('yoruLine'),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontFamily: 'Inter',
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.only(top: topInset),
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: ClipRect(
          child: Stack(
            children: [
              Positioned.fill(
                child: _HeaderSpace(
                  height: _headerHeight,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: FadeTransition(
                      opacity: seen,
                      child: switch (view) {
                        LibraryView.songs => const _SongList(),
                        LibraryView.albums => const _AlbumList(),
                        LibraryView.artists => const _ArtistList(),
                        LibraryView.playlists => const _PlaylistList(),
                      },
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: !visible,
                  child: AnimatedSlide(
                    offset: visible ? Offset.zero : const Offset(0, -1),
                    duration: Duration(milliseconds: visible ? 220 : 260),
                    curve: visible ? Curves.easeOutCubic : Curves.easeInCubic,
                    child: AnimatedOpacity(
                      opacity: visible ? 1 : 0,
                      duration: Duration(milliseconds: visible ? 180 : 260),
                      curve: visible ? Curves.easeOut : Curves.easeInOut,
                      child: _SizeReporter(
                        onHeight: (h) {
                          if (h != _headerHeight) {
                            setState(() => _headerHeight = h);
                          }
                        },
                        child: header,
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
  }
}

class _HeaderSpace extends InheritedWidget {
  const _HeaderSpace({required this.height, required super.child});

  final double height;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HeaderSpace>()?.height ?? 0;

  @override
  bool updateShouldNotify(_HeaderSpace old) => old.height != height;
}

class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSizeReporter renderObject,
  ) => renderObject.onHeight = onHeight;
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h == _last) return;
    _last = h;
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(h));
  }
}

class _ViewTitle extends StatelessWidget {
  const _ViewTitle({required this.view, this.onSelect});

  final LibraryView view;
  final ValueChanged<LibraryView>? onSelect;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      view.label(context.l),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Colors.white,
        fontFamily: 'Inter',
        fontSize: 30,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
    );
    final pick = onSelect;
    if (pick == null) return text;
    return RoomyInk(
      room: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      onTap: () {
        final box = context.findRenderObject()! as RenderBox;
        showContextMenu(
          context,
          box.localToGlobal(box.size.bottomLeft(Offset.zero)),
          [
            for (final v in LibraryView.values)
              MenuAction(
                v.label(context.l),
                v == view ? Icons.check_rounded : v.icon,
                () => pick(v),
              ),
          ],
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: text),
            const SizedBox(width: 2),
            const Icon(
              Icons.expand_more_rounded,
              color: Colors.white70,
              size: 26,
            ),
          ],
        ),
      ),
    );
  }
}

double _underHeader(BuildContext context) =>
    AppLayout.on(context) == AppLayout.desktop ? _HeaderSpace.of(context) : 0;

EdgeInsets _listPadding(BuildContext context) => EdgeInsets.fromLTRB(
  16,
  _HeaderSpace.of(context) + 4,
  16,
  MediaQuery.paddingOf(context).bottom + 24,
);

class _SongList extends StatelessWidget {
  const _SongList();

  @override
  Widget build(BuildContext context) {
    final songs = context.select<LibraryController, List<Song>>((l) => l.songs);
    if (songs.isEmpty) {
      return _EmptyState(
        context.select<LibraryController, bool>((l) => l.isScanning)
            ? context.l.scanningMusic
            : context.l.noSongsYet,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) Tip.songMenu.showOnce(context);
    });
    final currentId = context.select<PlayerController, String?>(
      (p) => p.current?.id,
    );
    final noted = context.select<CollectionsController, Set<String>>(
      (c) => {
        for (final s in songs)
          if (c.hasNote(s.id)) s.id,
      },
    );
    return FastScrollList(
      under: _underHeader(context),
      padding: _listPadding(context),
      itemCount: songs.length,
      prototypeItem: MediaRow.prototype,
      labelOf: (i) => songs[i].title,
      itemBuilder: (context, i) {
        final s = songs[i];
        return SongSwipe(
          song: s,
          child: MenuTarget(
            actions: (context) => songActions(context, s),
            child: MediaRow(
              title: s.title,
              subtitle: artistOrUnknown(s.artist, context.l),
              coverKey: s.coverKey,
              trailing: formatDuration(s.durationMs),
              active: s.id == currentId,
              enabled: s.available,
              noted: noted.contains(s.id),
              onTap: () => context.read<PlayerController>().playQueue(
                songs,
                startIndex: i,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AlbumList extends StatelessWidget {
  const _AlbumList();

  static List<Album> sorted(List<Album> albums, _AlbumSort sort) {
    final list = List.of(albums);
    String low(String s) => s.toLowerCase();
    switch (sort) {
      case _AlbumSort.name:
        break;
      case _AlbumSort.artist:
        list.sort((a, b) {
          final c = low(a.artist).compareTo(low(b.artist));
          return c != 0 ? c : (a.year ?? 0).compareTo(b.year ?? 0);
        });
      case _AlbumSort.year:
        list.sort((a, b) => (b.year ?? 0).compareTo(a.year ?? 0));
      case _AlbumSort.added:
        list.sort((a, b) => _addedOf(b).compareTo(_addedOf(a)));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final albums = context.select<LibraryController, List<Album>>(
      (l) => l.albums,
    );
    if (albums.isEmpty) {
      return _EmptyState(
        context.select<LibraryController, bool>((l) => l.isScanning)
            ? context.l.scanningMusic
            : context.l.noAlbumYet,
      );
    }
    return ValueListenableBuilder(
      valueListenable: _Sorts.albums,
      builder: (context, sort, _) {
        final list = sorted(albums, sort);
        return _CardRows(
          count: list.length,
          labelOf: (i) => switch (sort) {
            _AlbumSort.artist => list[i].artist,
            _AlbumSort.year => '${list[i].year ?? ''}',
            _ => list[i].title,
          },
          cardOf: (context, i, size) => _AlbumCard(album: list[i], size: size),
        );
      },
    );
  }
}

class _ArtistList extends StatelessWidget {
  const _ArtistList();

  @override
  Widget build(BuildContext context) {
    final artists = context.select<LibraryController, List<Artist>>(
      (l) => l.artists,
    );
    if (artists.isEmpty) {
      return _EmptyState(
        context.select<LibraryController, bool>((l) => l.isScanning)
            ? context.l.scanningMusic
            : context.l.noArtistYet,
      );
    }
    return FastScrollList(
      under: _underHeader(context),
      padding: _listPadding(context),
      itemCount: artists.length,
      prototypeItem: MediaRow.prototype,
      labelOf: (i) => artists[i].name,
      itemBuilder: (context, i) {
        final a = artists[i];
        return MenuTarget(
          actions: (context) =>
              songsActions(context, [for (final s in a.songs) s.id]),
          child: MediaRow(
            title: a.name,
            subtitle: joinNatural(a.genres, context.l),
            coverKey: a.coverKey,
            circle: true,
            onTap: () => ArtistPage.open(context, a),
          ),
        );
      },
    );
  }
}

class _PlaylistList extends StatelessWidget {
  const _PlaylistList();

  static List<Playlist> sorted(List<Playlist> playlists, _PlaylistSort sort) {
    final list = List.of(playlists);
    switch (sort) {
      case _PlaylistSort.yours:
        break;
      case _PlaylistSort.name:
        list.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case _PlaylistSort.updated:
        list.sort((a, b) => b.updatedMs.compareTo(a.updatedMs));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final collections = context.watch<CollectionsController>();
    final lib = context.watch<LibraryController>();
    final favourites = lib.songsByIds(collections.favouriteIds);

    return ValueListenableBuilder(
      valueListenable: _Sorts.playlists,
      builder: (context, sort, _) {
        final playlists = sorted(collections.playlists, sort);
        return _CardRows(
          count: playlists.length + 2,
          labelOf: (i) =>
              i == 0 || i > playlists.length ? '' : playlists[i - 1].name,
          cardOf: (context, i, size) {
            if (i == 0) {
              return CollectionCard(
                title: context.l.favourites,
                subtitle: context.l.songCount(favourites.length),
                coverKey: coverOf(favourites),
                size: size,
                centered: true,
                onTap: (cover) => FavouritesPage.open(context, cover),
              );
            }
            if (i > playlists.length) {
              return NewCollectionCard(
                label: context.l.newPlaylist,
                size: size,
                onTap: () => _newPlaylist(context),
              );
            }
            final p = playlists[i - 1];
            final songs = lib.songsByIds(p.songIds);
            return MenuTarget(
              actions: (context) => playlistActions(context, p),
              child: CollectionCard(
                title: p.name,
                subtitle: songs.isEmpty
                    ? context.l.empty
                    : context.l.songCount(songs.length),
                coverKey: playlistCoverOf(context, p.id, songs),
                size: size,
                centered: true,
                onTap: (cover) => PlaylistPage.open(context, p.id, cover),
              ),
            );
          },
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(this.message, {this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const YoruAvatar(size: 64),
          const SizedBox(height: 12),
          Text(
            message,
            style: const TextStyle(color: Colors.white38, fontFamily: 'Inter'),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}
