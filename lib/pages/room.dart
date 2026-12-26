import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/layout.dart';
import '../app/motion.dart';
import '../app/theme.dart';
import '../l10n/l10n.dart';
import '../models/song.dart';
import '../providers/player_controller.dart';
import '../providers/room_controller.dart';
import '../providers/shell_controller.dart';
import '../services/room/finder.dart';
import '../services/room/session.dart';
import '../widgets/context_menu.dart';
import '../widgets/cover_art.dart';
import '../widgets/desktop_shell.dart';
import '../widgets/faded_edges.dart';
import '../widgets/mini_shell.dart';
import '../widgets/room_people.dart';
import '../widgets/room_sheets.dart';
import '../widgets/rounded_ink.dart';
import '../widgets/song_credit.dart';
import '../widgets/tips.dart';
import '../widgets/top_navbar.dart';
import 'music_player.dart';

TextStyle _type(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = Colors.white,
  double? height,
}) => TextStyle(
  color: color,
  fontFamily: 'Inter',
  fontSize: size,
  fontWeight: weight,
  height: height,
);

class RoomPage extends StatefulWidget {
  const RoomPage({super.key});

  static Route<dynamic>? shown;

  static void open(BuildContext context) {
    final onRoom = context.read<ShellController?>()?.onRoom;
    if (onRoom != null) return onRoom();
    unawaited(pushMotion(context, ScreenMotion.room, (_) => const RoomPage()));
  }

  @override
  State<RoomPage> createState() => _RoomPageState();
}

class _RoomPageState extends State<RoomPage> {
  late final RoomController _room = context.read<RoomController>();
  late final AppLifecycleListener _life;
  Route<dynamic>? _route;
  bool _awake = true;
  bool _seen = false;

  @override
  void initState() {
    super.initState();
    _room.addListener(_tend);
    _life = AppLifecycleListener(
      onShow: () {
        _awake = true;
        _tend();
      },
      onHide: () {
        _awake = false;
        _tend();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    RoomPage.shown = _route;
    _seen = TickerMode.valuesOf(context).enabled;
    scheduleMicrotask(_tend);
  }

  @override
  void dispose() {
    _room.removeListener(_tend);
    _life.dispose();
    if (RoomPage.shown == _route) RoomPage.shown = null;
    _room.watched = false;
    scheduleMicrotask(_room.stopLooking);
    super.dispose();
  }

  void _tend() {
    if (!mounted) return;
    _room.watched = _seen && _awake;
    if (_room.watched && !_room.inside) {
      unawaited(_room.look());
    } else {
      _room.stopLooking();
    }
  }

  @override
  Widget build(BuildContext context) {
    final inside = context.select<RoomController, bool>((r) => r.inside);
    return MiniShell(
      spot: RailSpot.more,
      child: AnimatedSwitcher(
        transitionBuilder: fadeSwitch,
        duration: const Duration(milliseconds: 340),
        reverseDuration: const Duration(milliseconds: 160),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) =>
            Stack(fit: StackFit.expand, children: [...previous, ?current]),
        child: inside
            ? const _Inside(key: ValueKey('inside'))
            : const _Lobby(key: ValueKey('lobby')),
      ),
    );
  }
}

class _Wide extends StatelessWidget {
  const _Wide({required this.child, this.width = 640});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: child,
    ),
  );
}

class RoomAction extends StatelessWidget {
  const RoomAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 52,
    this.quiet = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final on = onPressed != null;
    final color = !on
        ? Colors.white38
        : quiet
        ? Colors.white
        : Colors.black;
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: quiet ? Colors.transparent : Colors.white,
        disabledBackgroundColor: quiet ? Colors.transparent : Colors.white12,
        foregroundColor: color,
        shape: const StadiumBorder(),
        side: quiet
            ? BorderSide(color: on ? Colors.white38 : Colors.white12)
            : null,
        minimumSize: Size(64, height),
        padding: EdgeInsets.symmetric(horizontal: height * 0.45),
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 22, color: color),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: _type(
                height < 48 ? 15 : 16,
                weight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Lobby extends StatelessWidget {
  const _Lobby({super.key});

  Future<void> _typed(BuildContext context) async {
    final room = context.read<RoomController>();
    final address = await askRoomAddress(context);
    if (address != null) await room.knock(address.host, address.port);
  }

  @override
  Widget build(BuildContext context) {
    final room = context.watch<RoomController>();
    final l = context.l;
    final asking = room.phase == RoomPhase.asking;
    final found = room.found;
    return Scaffold(
      backgroundColor: AppColors.background,
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(GlassTopBar.heightOf(context)),
        child: GlassTopBar(
          title: l.room,
          leading: IconButton(
            tooltip: l.back,
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 20,
            ),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          trailing: const SizedBox(width: 48),
        ),
      ),
      resizeToAvoidBottomInset: false,
      body: LayoutBuilder(
        builder: (context, c) {
          final inset = MediaQuery.paddingOf(context);
          final side = math.max(20.0, (c.maxWidth - 640) / 2);
          final padding = EdgeInsets.fromLTRB(
            side,
            inset.top + 22,
            side,
            inset.bottom + 20,
          );
          final phone = AppLayout.on(context) == AppLayout.phone;
          return SingleChildScrollView(
            padding: padding,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: phone
                    ? math.max(0, c.maxHeight - padding.vertical)
                    : 0,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l.roomHeadline,
                        style: _type(28, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l.roomHeadlineBody,
                        style: _type(15, color: Colors.white70),
                      ),
                      const SizedBox(height: 26),
                      Row(
                        children: [
                          Text(
                            l.roomNearby,
                            style: _type(18, weight: FontWeight.w600),
                          ),
                          if (room.online && !asking && found.isEmpty) ...[
                            const SizedBox(width: 10),
                            const SizedBox.square(
                              dimension: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white54,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: asking
                            ? const _Waiting()
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (!room.online && found.isEmpty)
                                    _Plain(
                                      icon: Icons.wifi_off_rounded,
                                      title: l.roomOffline,
                                      body: l.roomOfflineBody,
                                    )
                                  else if (found.isEmpty)
                                    Text(
                                      l.roomNone,
                                      style: _type(
                                        14,
                                        color: Colors.white70,
                                        height: 1.4,
                                      ),
                                    ),
                                  for (final (i, near) in found.indexed)
                                    Padding(
                                      key: ValueKey(near.card.id),
                                      padding: EdgeInsets.only(
                                        top: i == 0 ? 0 : 12,
                                      ),
                                      child: RoomFoundCard(
                                        room: near,
                                        thumb: room.thumbOf(near),
                                      ),
                                    ),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TileBleed(
                                      child: TextButton(
                                        style: TextButton.styleFrom(
                                          padding: TileBleed.padding,
                                        ),
                                        onPressed: () => _typed(context),
                                        child: Text(
                                          l.roomNotShown,
                                          style: _type(
                                            14,
                                            weight: FontWeight.w600,
                                            color: Colors.white70,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        l.roomOwnTitle,
                        style: _type(18, weight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l.roomOwnBody,
                        style: _type(14, color: Colors.white70, height: 1.4),
                      ),
                      const SizedBox(height: 16),
                      RoomAction(
                        label: l.roomOpen,
                        quiet: true,
                        onPressed: room.phase == RoomPhase.outside
                            ? () => unawaited(room.open())
                            : null,
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 30),
                      _MyName(name: room.myName),
                      const SizedBox(height: 18),
                      Text(
                        l.roomLobbyNote,
                        style: _type(12, color: Colors.white54, height: 1.4),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MyName extends StatelessWidget {
  const _MyName({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => RoomyInk(
    onTap: () => unawaited(askRoomName(context)),
    room: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    borderRadius: const BorderRadius.all(Radius.circular(18)),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          RoomSeat(name, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l.roomMyName,
                  style: _type(13, color: Colors.white70),
                ),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _type(16, weight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(Icons.edit_outlined, color: Colors.white70, size: 20),
        ],
      ),
    ),
  );
}

class _Plain extends StatelessWidget {
  const _Plain({required this.title, required this.body, this.icon});

  final String title;
  final String body;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Icon(icon, color: Colors.white70, size: 22),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: _type(16, weight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(body, style: _type(14, color: Colors.white70, height: 1.4)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) {
    final room = context.watch<RoomController>();
    final l = context.l;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              room.name.isEmpty ? l.roomKnocking : l.roomAsking(room.name),
              style: _type(15, weight: FontWeight.w600, height: 1.3),
            ),
          ),
          const SizedBox(width: 10),
          RoomAction(
            label: l.cancel,
            height: 42,
            quiet: true,
            onPressed: room.cancelKnock,
          ),
        ],
      ),
    );
  }
}

class RoomFoundCard extends StatelessWidget {
  const RoomFoundCard({super.key, required this.room, this.thumb});

  static const height = 176.0;

  final FoundRoom room;
  final Uint8List? thumb;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final card = room.card;
    final thumb = this.thumb;
    final song = [
      card.title,
      card.artist,
    ].where((text) => text.isNotEmpty).join(' · ');
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              color: const Color(0xFF2A2A2A),
              child: thumb == null
                  ? null
                  : RepaintBoundary(
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: 20,
                          sigmaY: 20,
                          tileMode: TileMode.clamp,
                        ),
                        child: Image.memory(
                          thumb,
                          fit: BoxFit.cover,
                          cacheWidth: 64,
                          gaplessPlayback: true,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                    ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x55000000), Color(0xAA000000)],
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox.square(
                          dimension: 64,
                          child: thumb == null
                              ? const CoverArt(
                                  coverKey: '',
                                  size: 64,
                                  radius: 12,
                                )
                              : Image.memory(
                                  thumb,
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                  filterQuality: FilterQuality.medium,
                                ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.roomOf(card.name),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _type(20, weight: FontWeight.w800),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              song.isEmpty ? l.roomEmptyTitle : song,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _type(14, color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      SeatRow(
                        initials: [
                          for (final letter in card.who.characters) letter,
                        ],
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l.roomPeople(card.people),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _type(14, color: Colors.white70),
                        ),
                      ),
                      RoomAction(
                        label: l.roomEnter,
                        height: 42,
                        onPressed: () => unawaited(
                          context.read<RoomController>().knock(
                            room.host,
                            card.port,
                            name: card.name,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Inside extends StatefulWidget {
  const _Inside({super.key});

  @override
  State<_Inside> createState() => _InsideState();
}

class _InsideState extends State<_Inside> {
  static const _side = 24.0;
  static const _wideFrom = 700.0;
  static const _tall = 1.2;
  static const _column = 520.0;
  static const _button = 52.0;

  Widget? _last;

  @override
  Widget build(BuildContext context) {
    final room = context.watch<RoomController>();
    final song = context
        .select<PlayerController, (Song?, int)>(
          (p) => (p.onStage ? p.current : null, p.revision),
        )
        .$1;
    if (!room.inside && _last != null) return _last!;
    final mini = AppLayout.on(context) == AppLayout.mini;
    final names = RoomNames.on(context);
    final owner = room.ownerOf(song)?.id;
    return _last = Material(
      color: AppColors.background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (song != null) const PlayerBackdrop(soft: true),
          SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, c) {
                final wide =
                    mini ||
                    (c.maxWidth >= _wideFrom &&
                        c.maxHeight < c.maxWidth * _tall);
                return Column(
                  children: [
                    _Bar(
                      room: room,
                      owner: owner,
                      height: mini ? GlassTopBar.miniHeight : 56,
                      tags: names || !wide ? null : _tags(context, room, owner),
                    ),
                    if (!names && !wide)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: _tags(context, room, owner, centered: true),
                      ),
                    for (final knock in room.knocks)
                      _KnockRow(key: ValueKey(knock.id), knock: knock),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, c) => wide
                            ? _beside(context, room, song, c.biggest)
                            : _stacked(context, room, song, c.biggest),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tags(
    BuildContext context,
    RoomController room,
    String? owner, {
    bool centered = false,
  }) => RoomTags(
    people: room.members,
    me: room.me,
    owner: owner,
    side: centered ? _side : RoomTags.fade,
    centered: centered,
    onTap: () => unawaited(showPeopleSheet(context)),
  );

  Widget _cover(BuildContext context, Song? song, double side) => RoomCover(
    side: side,
    coverKey: song?.coverKey,
    onTap: () => _openPlayer(context),
  );

  List<Widget> _songs(BuildContext context, RoomController room, Song? song) =>
      song == null
      ? const [_OwnSong()]
      : [_Now(song: song), ..._next(context, room)];

  static void _openPlayer(BuildContext context) {
    if (DesktopShell.maybeOf(context) == null) {
      unawaited(MusicPlayerPage.open(context));
    } else {
      context.read<ShellController>().onPlayer?.call();
    }
  }

  Widget _share(BuildContext context, {double height = _button}) => RoomAction(
    label: context.l.roomShare,
    icon: Icons.add_rounded,
    height: height,
    onPressed: () => unawaited(showShareSheet(context)),
  );

  List<Widget> _next(BuildContext context, RoomController room) {
    final rows = room.lineup.skip(1).toList();
    if (rows.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 2),
        child: Text(
          context.l.upNext,
          style: _type(18, weight: FontWeight.w600),
        ),
      ),
      for (final (i, entry) in rows.indexed)
        _NextRow(key: ValueKey(entry.room.id), entry: entry, index: i + 1),
    ];
  }

  Widget _stacked(
    BuildContext context,
    RoomController room,
    Song? song,
    Size size,
  ) {
    final foot = MediaQuery.paddingOf(context).bottom;
    final width = math.min(size.width - _side * 2, _column);
    final side = (size.width - width) / 2;
    final cover = math.min(width, math.max(170.0, size.height - foot - 376));
    return Stack(
      children: [
        Positioned.fill(
          child: ListView(
            padding: EdgeInsets.fromLTRB(side, 6, side, _button + 64 + foot),
            children: [
              Center(child: _cover(context, song, cover)),
              const SizedBox(height: 16),
              ..._songs(context, room, song),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: _button + 72 + foot,
          child: const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00000000),
                    Color(0xCC000000),
                    Color(0xE6000000),
                  ],
                  stops: [0, 0.55, 1],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: side,
          right: side,
          bottom: 12 + foot,
          child: _share(context),
        ),
      ],
    );
  }

  Widget _beside(
    BuildContext context,
    RoomController room,
    Song? song,
    Size size,
  ) {
    final low = size.height < 420;
    final top = low ? 0.0 : math.min(size.height * 0.08, 56.0);
    final gap = low ? 24.0 : 40.0;
    final right = (math.min(size.width, 1080.0) - _side * 2 - gap) / 2;
    return _Wide(
      width: 1080,
      child: Padding(
        padding: EdgeInsets.only(
          left: _side,
          bottom: MediaQuery.paddingOf(context).bottom + (low ? 8 : 24),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: top),
                child: LayoutBuilder(
                  builder: (context, c) => Align(
                    alignment: low ? Alignment.topLeft : Alignment.topCenter,
                    child: _cover(
                      context,
                      song,
                      math.min(math.min(c.maxWidth, c.maxHeight), 460),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(width: gap),
            SizedBox(
              width: right + _side,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: FadedEdges(
                      axis: Axis.vertical,
                      start: math.min(18, top),
                      end: low ? 18 : 28,
                      child: ListView(
                        padding: EdgeInsets.only(
                          top: top,
                          right: _side,
                          bottom: low ? 18 : 28,
                        ),
                        children: _songs(context, room, song),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: _side),
                    child: _share(context, height: low ? 44 : _button),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.room, required this.height, this.owner, this.tags});

  final RoomController room;
  final double height;
  final String? owner;
  final Widget? tags;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final phone = AppLayout.on(context) == AppLayout.phone;
    final tags = this.tags;
    final people = room.members;
    final title = RoomyInk(
      onTap: () => unawaited(showPeopleSheet(context)),
      room: EdgeInsets.symmetric(horizontal: tags == null ? 0 : 10),
      borderRadius: BorderRadius.circular(14),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: math.min(1.2, height / 46),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: tags == null
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (tags == null) const SizedBox(width: 20),
                Flexible(
                  child: Text(
                    room.hosting ? l.roomYours : l.roomOf(room.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _type(18, weight: FontWeight.w800),
                  ),
                ),
                const Icon(
                  Icons.expand_more_rounded,
                  color: Colors.white70,
                  size: 20,
                ),
              ],
            ),
            if (RoomNames.on(context) && people.length > 1)
              RoomNames(people: people, me: room.me, owner: owner)
            else
              Text(
                l.roomPeopleHere(people.length),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _type(12, color: Colors.white70),
              ),
          ],
        ),
      ),
    );
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            IconButton(
              tooltip: l.back,
              icon: Icon(
                phone
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: phone ? 32 : 20,
              ),
              padding: EdgeInsets.zero,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            if (tags == null)
              Expanded(child: title)
            else ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: title,
              ),
              const SizedBox(width: 6),
              Expanded(child: tags),
            ],
            IconButton(
              tooltip: room.hosting ? l.roomClose : l.roomLeave,
              icon: const Icon(
                Icons.logout_rounded,
                color: Colors.white,
                size: 22,
              ),
              onPressed: () => unawaited(leaveRoom(context)),
            ),
          ],
        ),
      ),
    );
  }
}

class _KnockRow extends StatelessWidget {
  const _KnockRow({super.key, required this.knock});

  final Knock knock;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return _Wide(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(24),
        ),
        child: OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          overflowAlignment: OverflowBarAlignment.end,
          overflowSpacing: 2,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                l.roomKnock(knock.name),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _type(14, weight: FontWeight.w600),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: TextButton(
                    onPressed: knock.refuse,
                    child: Text(
                      l.roomRefuse,
                      style: _type(
                        14,
                        weight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),
                Flexible(
                  child: RoomAction(
                    label: l.roomAccept,
                    height: 38,
                    onPressed: knock.accept,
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

class _Now extends StatelessWidget {
  const _Now({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final playing = context.select<PlayerController, bool>((p) => p.isPlaying);
    final lead = context.select<PlayerController, bool>((p) => p.mayLead);
    final hasNext = context.select<PlayerController, bool>((p) => p.hasNext);
    final room = context.watch<RoomController>();
    final l = context.l;
    final status = room.away
        ? l.roomReturning
        : room.hushed
        ? l.roomHushed
        : room.state.waiting
        ? l.roomPreparing
        : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _type(22, weight: FontWeight.w700),
                  ),
                  SongCredit(song, style: _type(15, color: Colors.white70)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: playing ? l.pause : l.play,
              iconSize: 44,
              padding: EdgeInsets.zero,
              color: Colors.white,
              icon: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              onPressed: player.togglePlay,
            ),
            if (lead)
              IconButton(
                tooltip: l.next,
                iconSize: 34,
                padding: EdgeInsets.zero,
                color: Colors.white,
                disabledColor: Colors.white30,
                icon: const Icon(Icons.fast_forward_rounded),
                onPressed: hasNext ? player.next : null,
              ),
          ],
        ),
        const SizedBox(height: 4),
        const PlayerSeekBar(),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: status.isEmpty
              ? const SizedBox(width: double.infinity)
              : Text(
                  status,
                  textAlign: TextAlign.center,
                  style: _type(12, color: Colors.white70, height: 1.4),
                ),
        ),
      ],
    );
  }
}

class _NextRow extends StatelessWidget {
  const _NextRow({super.key, required this.entry, required this.index});

  final RoomEntry entry;
  final int index;

  @override
  Widget build(BuildContext context) {
    final room = context.read<RoomController>();
    final player = context.read<PlayerController>();
    final owner = room.memberOf(entry.room.owner);
    final names = RoomNames.on(context);
    final l = context.l;
    final mayDrop = room.mayDrop(entry);
    void drop() => room.drop(entry);
    final mayJump = context.select<PlayerController, bool>((p) => p.mayJump);
    void jump() => unawaited(player.jumpTo(index));
    final row = TileBleed(
      child: RoomSongRow(
        song: entry.song,
        onTap: mayJump ? jump : null,
        credited: !names,
        end: !names || owner == null || room.members.length < 2
            ? null
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(
                  owner.id == room.me ? l.roomYou : owner.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: _type(
                    13,
                    color: owner.away ? Colors.white38 : Colors.white70,
                  ),
                ),
              ),
      ),
    );
    if (Tip.onTouch) {
      return Dismissible(
        key: ValueKey(entry.room.id),
        direction: mayDrop
            ? DismissDirection.endToStart
            : DismissDirection.none,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.white12,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.remove_circle_outline_rounded,
            color: Colors.white,
          ),
        ),
        onDismissed: (_) => drop(),
        child: row,
      );
    }
    return MenuTarget(
      actions: (_) => [
        if (mayJump) MenuAction(l.play, Icons.play_arrow_rounded, jump),
        if (mayDrop)
          MenuAction(l.remove, Icons.remove_circle_outline_rounded, drop),
      ],
      child: row,
    );
  }
}

class _OwnSong extends StatelessWidget {
  const _OwnSong();

  @override
  Widget build(BuildContext context) {
    final own = context
        .select<PlayerController, (Song?, int)>((p) => (p.current, p.revision))
        .$1;
    if (own == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.l.roomYourSong, style: _type(18, weight: FontWeight.w600)),
        const SizedBox(height: 2),
        TileBleed(child: ShareRow(song: own)),
      ],
    );
  }
}
