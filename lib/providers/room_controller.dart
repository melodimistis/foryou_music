import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/song.dart';
import '../services/covers/cover_store.dart';
import '../services/lyrics/lyrics_service.dart';
import '../services/room/clock.dart';
import '../services/room/finder.dart';
import '../services/room/goods.dart';
import '../services/room/keeper.dart';
import '../services/room/pilot.dart';
import '../services/room/player.dart';
import '../services/room/player_android.dart';
import '../services/room/player_desktop.dart';
import '../services/room/session.dart';
import '../services/room/state.dart';
import '../services/room/wire.dart';
import 'notice_controller.dart';
import 'player_controller.dart';
import 'player_stage.dart';
import 'settings_controller.dart';

enum RoomPhase { outside, opening, asking, inside }

typedef RoomEntry = ({RoomSong room, Song song});

typedef RoomCredit = ({String name, bool mine});

class RoomController extends ChangeNotifier {
  RoomController({
    required this.player,
    required this.settings,
    required this.notices,
    required this.lyrics,
    required this.songById,
    required this.recordPlay,
    RoomKeeper? keeper,
    RoomPlayer Function()? makePlayer,
    Directory? coversDir,
    this.port = roomPort,
    this.radio = const RoomRadio(),
    File? Function(String coverKey) coverFile = CoverStore.fileFor,
  }) : keeper = keeper ?? RoomKeeper(),
       _makePlayer = makePlayer ?? _platformPlayer,
       _packer = RoomPacker(
         wordsOf: (song) async => (await lyrics.textOf(song))?.pack(),
         coverFile: coverFile,
       ),
       _covers = GuestCovers(
         coversDir ??
             CoverStore.guestDir ??
             Directory('${Directory.systemTemp.path}/foryou_room_covers'),
       ) {
    stage = RoomStage._(this);
    lyrics.borrow = _borrowWords;
    this.keeper
      ..onLeave = (() => unawaited(leave()))
      ..onAnswer = answer;
    settings.addListener(_onSettings);
    unawaited(_learnName());
  }

  final PlayerController player;
  final SettingsController settings;
  final NoticeController notices;
  final LyricsService lyrics;
  final Song? Function(String id) songById;
  final Future<void> Function(String songId) recordPlay;
  final RoomKeeper keeper;
  final int port;
  final RoomRadio radio;
  final RoomPlayer Function() _makePlayer;
  final RoomPacker _packer;
  final GuestCovers _covers;
  late final RoomStage stage;

  final _mine = <String, Song>{};
  final _borrowed = <String, Song>{};
  final _arrived = <String>{};
  final _dropped = <String>{};
  final _undone = <String>{};
  final _heard = <String>{};
  String? _onNow;
  final _packing = <String>{};
  final _badArts = <String, int>{};
  final _thumbs = <String, Uint8List>{};
  final _peeked = <String>{};
  final _told = <int>{};
  final _audioSubs = <StreamSubscription<dynamic>>[];

  RoomPhase _phase = RoomPhase.outside;
  RoomSession? _session;
  RoomPilot? _pilot;
  RoomAsk? _ask;
  Beacon? _beacon;
  Finder? _finder;
  Timer? _netTimer;
  String _deviceName = 'ForYou';
  String _asked = '';
  String _keptText = '';
  String _beaconId = '';
  Uint8List? _thumb;
  String _thumbArt = '';
  List<RoomEntry> _lineup = const [];
  bool _looking = false;
  int _looks = 0;
  bool _online = true;
  bool _byCall = false;
  bool _fetching = false;
  bool _stale = false;
  bool _disposed = false;
  int? _audioSession;

  void Function(int? id)? onAudioSession;

  static RoomPlayer _platformPlayer() =>
      Platform.isAndroid ? AndroidPlayer() : DesktopPlayer();

  RoomPhase get phase => _phase;

  bool get inside => _session != null;

  bool get hosting => _session?.hosting ?? false;

  bool get away => _session?.away ?? false;

  bool get hushed => _pilot?.hushed ?? false;

  bool watched = false;

  bool get online => _online;

  String get name => _session?.room ?? _asked;

  String get me => _session?.me ?? '';

  String get myName => settings.roomName ?? _deviceName;

  int? get audioSession => _audioSession;

  ValueListenable<int?>? get drift => _pilot?.drift;

  List<RoomMember> get members => _session?.members ?? const [];

  List<RoomEntry> get lineup => _lineup;

  RoomState get state => _session?.state ?? const RoomState();

  List<Knock> get knocks =>
      _session is RoomHost ? (_session! as RoomHost).knocks : const [];

  List<FoundRoom> get found => _finder?.rooms ?? const [];

  Uint8List? thumbOf(FoundRoom room) => _thumbs[room.card.art];

  RoomMember? memberOf(String id) => _session?.memberOf(id);

  RoomEntry? entryOf(Song? song) {
    for (final entry in _lineup) {
      if (entry.song.id == song?.id) return entry;
    }
    return null;
  }

  RoomMember? ownerOf(Song? song) {
    final entry = entryOf(song);
    return entry == null ? null : memberOf(entry.room.owner);
  }

  bool isMine(RoomEntry entry) => entry.room.owner == me;

  RoomCredit? creditOf(Song song) {
    final entry = entryOf(song);
    if (entry == null) return null;
    final owner = memberOf(entry.room.owner);
    return owner == null ? null : (name: owner.name, mine: isMine(entry));
  }

  bool mayDrop(RoomEntry entry) => _session?.mayDrop(entry.room) ?? false;

  Duration get livePosition {
    final session = _session;
    final song = session?.state.song;
    if (session == null || song == null) return Duration.zero;
    final now = session.state.positionAt(session.clock.now);
    final most = song.ms * 1000;
    return Duration(microseconds: most > 0 && now > most ? most : now);
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _learnName() async {
    _deviceName = cleanName(await keeper.deviceName());
    _changed();
  }

  void _onSettings() {
    _pilot?.retune();
    final trim = settings.roomTrim * 1000;
    final pilot = _pilot;
    if (pilot != null && pilot.follower.trim != trim) {
      pilot.retrim(trim).ignore();
    }
    _changed();
  }

  Future<void> look() async {
    if (_looking) return;
    _looking = true;
    final look = ++_looks;
    unawaited(keeper.listen(true));
    unawaited(_checkNet());
    _netTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_checkNet()),
    );
    try {
      final finder = await radio.listen(_onFound);
      if (!_looking || look != _looks) return finder.close();
      _finder = finder;
    } on Object catch (error) {
      debugPrint('Room search unavailable: $error');
    }
  }

  void stopLooking() {
    if (!_looking) return;
    _looking = false;
    _netTimer?.cancel();
    _finder?.close();
    _finder = null;
    _thumbs.clear();
    _peeked.clear();
    unawaited(keeper.listen(false));
  }

  Future<void> _checkNet() async {
    var online = true;
    try {
      online = (await radio.addresses()).isNotEmpty;
    } on Object {
      online = true;
    }
    if (online == _online) return;
    _online = online;
    _changed();
  }

  void _onFound() {
    for (final room in found) {
      final art = room.card.art;
      if (art.isEmpty || !_peeked.add(art)) continue;
      unawaited(_peek(room, art));
    }
    _changed();
  }

  Future<List<String>> addresses() async {
    final session = _session;
    if (session is! RoomHost) return const [];
    try {
      return [
        for (final host in await radio.addresses())
          writeAddress(host, session.port),
      ];
    } on Object {
      return const [];
    }
  }

  Future<void> _peek(FoundRoom room, String art) async {
    final card = await lookInside(room.host, room.card.port);
    final bytes = card == null ? null : artOfCard(card);
    if (bytes == null || !await isSafeCover(bytes) || !_looking) return;
    _thumbs[art] = bytes;
    _changed();
  }

  Future<void> open() async {
    if (_phase != RoomPhase.outside) return;
    _phase = RoomPhase.opening;
    _changed();
    try {
      final host = await RoomHost.open(myName, port: port);
      _beaconId = token(12);
      host
        ..card = (() => {if (_thumb case final art?) 'art': base64.encode(art)})
        ..onUnplayable = (song) => _tellBroken(song);
      _enter(host);
      _beacon = await radio.speak(() => _cardOf(host));
      if (!identical(_session, host)) _shutBeacon();
    } on Object catch (error) {
      debugPrint('Room could not open: $error');
      if (_session == null) {
        _phase = RoomPhase.outside;
        _tell(_l.roomOpenFailed, Icons.wifi_off_rounded);
        _changed();
      }
    }
  }

  Future<void> knock(String host, int port, {String name = ''}) async {
    if (_phase != RoomPhase.outside) return;
    _phase = RoomPhase.asking;
    _asked = name;
    _keep(_l.room, name.isEmpty ? _l.roomKnocking : _l.roomAsking(name));
    _changed();
    final ask = _ask = RoomAsk(myName, host, port)
      ..onWait = (room) {
        _asked = room;
        _keep(_l.room, _l.roomAsking(room));
        _changed();
      };
    try {
      final guest = await ask.answer;
      if (!identical(_ask, ask)) return unawaited(guest.close());
      _ask = null;
      _enter(guest);
    } on RoomRefused catch (refused) {
      if (!identical(_ask, ask)) return;
      _ask = null;
      _phase = RoomPhase.outside;
      _rest();
      _tell(switch (refused.why) {
        RoomBye.full => _l.roomFull,
        RoomBye.version => _l.roomVersion,
        RoomBye.closed => _l.roomClosed(_asked),
        null => _l.roomUnreachable,
        _ => _l.roomRefused(_asked),
      }, Icons.meeting_room_outlined);
      _changed();
    }
  }

  void cancelKnock() {
    final ask = _ask;
    if (ask == null) return;
    _ask = null;
    ask.cancel();
    _phase = RoomPhase.outside;
    _rest();
    _changed();
  }

  void _enter(RoomSession session) {
    stopLooking();
    final voice = _makePlayer();
    _session = session;
    _phase = RoomPhase.inside;
    session
      ..onChange = _sync
      ..onDeed = _tellDeed
      ..onEnd = () => _over(session);
    voice.onSession = (id) {
      _audioSession = id;
      onAudioSession?.call(id);
    };
    _pilot =
        RoomPilot(
            session: session,
            player: voice,
            trim: settings.roomTrim * 1000,
            volumeOf: (song) =>
                player.normalization.factorFor(_songOf(session, song)),
          )
          ..onUnplayable = (song) {
            _tellBroken(song);
          }
          ..onDenied = _hush;
    _listenToCalls();
    _sync();
    player.enter(stage);
  }

  void _listenToCalls() {
    if (!Platform.isAndroid) return;
    unawaited(
      AudioSession.instance.then((audio) {
        if (_session == null) return;
        _audioSubs
          ..add(
            audio.interruptionEventStream.listen((event) {
              if (event.type == AudioInterruptionType.duck) return;
              if (event.begin) {
                if (!stage.isPlaying) return;
                _byCall = event.type == AudioInterruptionType.pause;
                _hush();
              } else if (_byCall && hushed) {
                _unhush();
              }
            }),
          )
          ..add(
            audio.becomingNoisyEventStream.listen((_) {
              if (stage.isPlaying) _hush();
            }),
          );
      }),
    );
  }

  void _hush() {
    _pilot?.hush(true);
    stage._refresh();
    _changed();
  }

  void _unhush() {
    _byCall = false;
    _pilot?.hush(false);
    stage._refresh();
    _changed();
  }

  void _over(RoomSession session) {
    if (!identical(_session, session)) return;
    final room = session.room;
    _tell(switch (session.bye) {
      RoomBye.closed => _l.roomClosed(room),
      RoomBye.removed => _l.roomRemoved(room),
      _ => _l.roomLost(room),
    }, Icons.meeting_room_outlined);
    unawaited(leave());
  }

  Future<void> leave() async {
    if (_ask != null) return cancelKnock();
    final session = _session;
    final pilot = _pilot;
    if (session == null) return;
    _session = null;
    _pilot = null;
    _phase = RoomPhase.outside;
    _asked = '';
    session
      ..onChange = null
      ..onDeed = null
      ..onEnd = null;
    _shutBeacon();
    for (final sub in _audioSubs) {
      unawaited(sub.cancel());
    }
    _audioSubs.clear();
    for (final id in _told) {
      unawaited(keeper.answered(id));
    }
    _told.clear();
    _lineup = const [];
    _mine.clear();
    _borrowed.clear();
    _arrived.clear();
    _dropped.clear();
    _undone.clear();
    _heard.clear();
    _onNow = null;
    _badArts.clear();
    _thumb = null;
    _thumbArt = '';
    _byCall = false;
    _packer.clear();
    lyrics.forgetBorrowed();
    stage._stop();
    player.leave();
    _changed();
    await (pilot?.close() ?? session.close());
    if (_session == null) await _covers.clear();
    if (_phase == RoomPhase.outside) _rest();
  }

  void _shutBeacon() {
    _beacon?.close();
    _beacon = null;
  }

  void answer(int id, bool yes) {
    for (final knock in knocks) {
      if (knock.id != id) continue;
      yes ? knock.accept() : knock.refuse();
      return;
    }
  }

  void remove(String member) {
    final session = _session;
    if (session is RoomHost) session.remove(member);
  }

  void drop(RoomEntry entry) => _dropAll([entry]);

  void _dropAll(Iterable<RoomEntry> entries) {
    final session = _session;
    if (session == null) return;
    final ids = [
      for (final entry in entries)
        if (session.mayDrop(entry.room)) entry.room.id,
    ];
    if (ids.isEmpty) return;
    final now = session.state.song?.id;
    if (ids.contains(now)) _undone.add(now!);
    final hidden = {...ids}..remove(now);
    _dropped.addAll(hidden);
    Timer(const Duration(seconds: 3), () => _dropped.removeAll(hidden));
    session.drop(ids);
    _sync();
  }

  bool _waits(RoomSession session, String id) =>
      !_dropped.contains(id) &&
      !_undone.contains(id) &&
      (session.songOf(id) != null || _pending(session, id));

  bool holds(Song song) {
    final session = _session;
    if (session == null) return false;
    if (_packing.contains(song.id)) return true;
    final now = session.state;
    return _mine.entries.any(
      (e) =>
          e.value.id == song.id &&
          (e.key == now.song?.id ? !now.ended : _waits(session, e.key)),
    );
  }

  bool holdsAll(Iterable<Song> songs) {
    var any = false;
    for (final song in songs) {
      if (holds(song)) {
        any = true;
      } else if (!_heard.contains(song.id)) {
        return false;
      }
    }
    return any;
  }

  int _spaceIn(RoomSession session) {
    final now = session.state.song?.id;
    final own = _mine.keys.where((id) => id != now && _waits(session, id));
    return math.max(0, RoomHost.mostEach - own.length - _packing.length);
  }

  void takeBack(Iterable<Song> songs) {
    final wanted = {for (final song in songs) song.id};
    final now = _session?.state.song?.id;
    _dropAll([
      for (final entry in _lineup)
        if (wanted.contains(entry.song.id) &&
            isMine(entry) &&
            entry.room.id != now)
          entry,
    ]);
  }

  Future<void> share(List<Song> songs, {bool quiet = false}) async {
    final session = _session;
    if (session == null || songs.isEmpty) return;
    if (session.away) return _tell(_l.roomReturning, Icons.wifi_off_rounded);
    final able = songs.where(RoomPacker.canShare).toList();
    if (able.isEmpty) return _tell(_l.roomCantShare, Icons.block_rounded);
    final seen = <String>{};
    final missing = able.where((s) => !holds(s) && seen.add(s.id)).toList();
    if (missing.isEmpty) {
      return _tell(_l.roomAlready, Icons.queue_music_rounded);
    }
    final unheard = missing.where((s) => !_heard.contains(s.id)).toList();
    final wanted = unheard.isEmpty ? missing : unheard;
    const most = RoomHost.mostEach;
    final fresh = wanted.take(_spaceIn(session)).toList();
    if (fresh.isEmpty) {
      return _tell(_l.roomMineFull(most), Icons.queue_music_rounded);
    }
    final left = wanted.length - fresh.length;
    _packing.addAll(fresh.map((s) => s.id));
    _changed();
    final goods = <RoomGoods>[];
    final mine = <String, Song>{};
    try {
      for (final song in fresh) {
        final item = await _packer.pack(song, session.me);
        if (item == null) continue;
        goods.add(item);
        mine[item.song.id] = song;
      }
      if (!identical(_session, session)) return;
      if (goods.isEmpty) return _tell(_l.roomCantShare, Icons.block_rounded);
      _mine.addAll(mine);
      session.share(goods);
    } finally {
      _packing.removeAll(fresh.map((s) => s.id));
      _changed();
    }
    if (quiet && left == 0) return;
    notices.show(
      left > 0
          ? _l.roomSharedPart(goods.length, left, most)
          : goods.length == 1
          ? _l.roomShared(_l.quotedTitle(goods.single.song.title))
          : _l.roomSharedMany(goods.length),
      icon: Icons.queue_music_rounded,
      duration: Duration(seconds: left > 0 ? 5 : 3),
      lines: left > 0 ? 4 : 2,
      actionLabel: _l.undo,
      onAction: () {
        if (!identical(_session, session)) return;
        final ids = {for (final item in goods) item.song.id};
        _dropAll(_lineup.where((e) => ids.contains(e.room.id)).toList());
      },
    );
  }

  AppLocalizations get _l => Language.current;

  void _tell(String message, IconData icon) =>
      notices.show(message, icon: icon, lines: 3);

  void _tellDeed(RoomMember who, RoomDeed deed) => _tell(
    switch (deed) {
      RoomDeed.play => _l.roomPlayedBy(who.name),
      RoomDeed.pause => _l.roomPausedBy(who.name),
      RoomDeed.next => _l.roomSkippedBy(who.name),
      RoomDeed.seek => _l.roomMovedBy(who.name),
      RoomDeed.jump => _l.roomPickedBy(who.name),
    },
    switch (deed) {
      RoomDeed.play || RoomDeed.jump => Icons.play_arrow_rounded,
      RoomDeed.pause => Icons.pause_rounded,
      RoomDeed.next => Icons.skip_next_rounded,
      RoomDeed.seek => Icons.linear_scale_rounded,
    },
  );

  void _tellBroken(RoomSong song) => _tell(
    _l.roomUnplayable(_l.quotedTitle(song.title)),
    Icons.error_outline_rounded,
  );

  Song _songOf(RoomSession session, RoomSong song) {
    if (song.owner == session.me) {
      final own = _mine[song.id];
      if (own != null) return songById(own.id) ?? own;
    }
    final art = song.art.isNotEmpty && _covers.has(song.art)
        ? GuestCovers.keyOf(song.art)
        : '';
    final old = _borrowed[song.id];
    if (old != null && old.coverKey == art) return old;
    return _borrowed[song.id] = Song(
      id: '${LyricsService.borrowedPrefix}${song.id}',
      title: song.title,
      titleFromFile: !song.named,
      artist: song.artist,
      album: song.album,
      albumArtist: song.albumArtist,
      durationMs: song.ms,
      year: song.year,
      trackNumber: song.track,
      discNumber: song.disc,
      trackGain: song.trackGain,
      albumGain: song.albumGain,
      format: song.format,
      sampleRate: song.sampleRate,
      bitrate: song.bitrate,
      bitDepth: song.bitDepth,
      coverKey: art,
      uri: '${LyricsService.borrowedPrefix}${song.id}',
      sourceId: Song.roomSource,
    );
  }

  void _sync() {
    final session = _session;
    if (session == null) return;
    final state = session.state;
    final now = state.ended ? null : state.song?.id;
    if (_onNow != now) {
      final gone = _mine[_onNow];
      if (gone != null && !_undone.contains(_onNow)) _heard.add(gone.id);
      _onNow = now;
    }
    final there = {?state.song?.id, for (final room in session.queue) room.id};
    _arrived.addAll(there.where(_mine.containsKey));
    final seen = <String>{};
    final lineup = <RoomEntry>[
      for (final room in [?state.song, ...session.queue])
        if (room.id == state.song?.id || !_dropped.contains(room.id))
          if (_songOf(session, room) case final song when seen.add(song.id))
            (room: room, song: song),
    ];
    final kept = {for (final e in lineup) e.room.id};
    _borrowed.removeWhere((id, _) => !kept.contains(id));
    _mine.removeWhere((id, _) => !session.shelf.containsKey(id));
    final fresh =
        lineup.length != _lineup.length ||
        lineup.indexed.any((e) => !identical(e.$2.song, _lineup[e.$1].song));
    _lineup = lineup;
    stage._refresh(fresh: fresh);
    if (session is RoomHost) _onKnocks(session);
    _keep(
      session.hosting ? _l.roomYours : _l.roomOf(session.room),
      _l.roomPeople(session.members.length),
      open: session.hosting,
    );
    _pilot?.lineUp();
    unawaited(_bringCovers(session));
    unawaited(_makeThumb(session));
    _changed();
  }

  bool _pending(RoomSession session, String id) {
    final goods = session.shelf[id];
    return goods != null &&
        !_arrived.contains(id) &&
        Local.now - goods.born < 5 * 1000 * 1000;
  }

  void refreshSongs() => _sync();

  void _onKnocks(RoomHost host) {
    final waiting = {for (final k in host.knocks) k.id};
    for (final id in _told.difference(waiting)) {
      unawaited(keeper.answered(id));
    }
    _told.retainAll(waiting);
    if (!keeper.active) return;
    final life = WidgetsBinding.instance.lifecycleState;
    if (life == null || life == AppLifecycleState.resumed) return;
    for (final knock in host.knocks) {
      if (!_told.add(knock.id)) continue;
      unawaited(
        keeper.knock(
          knock.id,
          _l.roomKnock(knock.name),
          _l.roomKnockBody(knock.name),
        ),
      );
    }
  }

  void _keep(String title, String text, {bool open = false}) {
    if ('$title\n$text' == _keptText) return;
    _keptText = '$title\n$text';
    unawaited(keeper.stay(title, text, open: open));
  }

  void _rest() {
    _keptText = '';
    unawaited(keeper.rest());
  }

  Future<void> _bringCovers(RoomSession session) async {
    _stale = true;
    if (_fetching) return;
    _fetching = true;
    try {
      while (identical(_session, session)) {
        _stale = false;
        final arts = <String, RoomSong>{};
        for (final song in [?session.state.song, ...session.queue]) {
          if (song.owner == session.me || song.art.isEmpty) continue;
          if (arts.length < GuestCovers.most) {
            arts.putIfAbsent(song.art, () => song);
          }
        }
        await _covers.only(arts.keys.toSet());
        RoomSong? next;
        for (final MapEntry(key: art, value: song) in arts.entries) {
          if (_covers.has(art) || (_badArts[art] ?? 0) > 2) continue;
          next = song;
          break;
        }
        if (next == null) {
          if (_stale) continue;
          return;
        }
        Uint8List? bytes;
        try {
          bytes = await session.whole(next, RoomPart.cover);
        } on Object {
          bytes = null;
        }
        if (!identical(_session, session)) return;
        if (bytes == null || !await _covers.keep(next.art, bytes)) {
          _badArts[next.art] = (_badArts[next.art] ?? 0) + 1;
          await Future<void>.delayed(const Duration(milliseconds: 600));
          continue;
        }
        _badArts.remove(next.art);
        if (!identical(_session, session)) return;
        scheduleMicrotask(_sync);
      }
    } finally {
      _fetching = false;
    }
  }

  Future<void> _makeThumb(RoomSession session) async {
    final song = session.state.song;
    final art = song?.art ?? '';
    if (session is! RoomHost || art == _thumbArt) return;
    if (art.isEmpty) {
      _thumbArt = '';
      _thumb = null;
      return;
    }
    Uint8List? bytes;
    if (song!.owner == session.me) {
      final cover = _mine[song.id]?.coverKey ?? '';
      if (cover.isEmpty) return;
      _thumbArt = art;
      bytes = await _packer.art(cover);
    } else if (_covers.has(art)) {
      _thumbArt = art;
      try {
        bytes = await File('${_covers.dir.path}/$art').readAsBytes();
      } on FileSystemException {
        bytes = null;
      }
    } else {
      return;
    }
    final small = bytes == null
        ? null
        : await shrinkCover(bytes, side: 200, light: 16 * 1024);
    if (identical(_session, session) && _thumbArt == art) _thumb = small;
  }

  RoomCard _cardOf(RoomHost host) {
    final song = host.state.song;
    return RoomCard(
      id: _beaconId,
      name: host.name,
      port: host.port,
      people: host.members.length,
      who: [for (final m in host.members) m.initial].join(),
      title: song?.title ?? '',
      artist: song?.artist ?? '',
      art: _thumb == null ? '' : _thumbArt,
    );
  }

  Future<LyricsText?> _borrowWords(Song song) async {
    final id = song.id.replaceFirst(LyricsService.borrowedPrefix, '');
    for (var i = 0; i < 6; i++) {
      final session = _session;
      final room = session?.songOf(id);
      if (session == null || room == null) return null;
      try {
        final bytes = await session.whole(room, RoomPart.words);
        return bytes == null ? null : LyricsText.unpack(bytes);
      } on Object {
        await Future<void>.delayed(const Duration(milliseconds: 700));
      }
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    settings.removeListener(_onSettings);
    stopLooking();
    unawaited(leave());
    stage.dispose();
    super.dispose();
  }
}

class RoomStage extends ChangeNotifier implements PlayerStage {
  RoomStage._(this._room);

  static const _every = Duration(milliseconds: 200);
  static const _answerIn = Duration(milliseconds: 600);

  final RoomController _room;
  final _positions = StreamController<Duration>.broadcast(sync: true);
  Timer? _ticker;
  int _revision = 0;
  bool _disposed = false;
  String _counted = '';
  Duration _frozen = Duration.zero;
  Completer<void>? _heard;

  RoomSession? get _session => _room._session;

  void _refresh({bool fresh = false}) {
    if (_disposed) return;
    if (fresh) _revision++;
    if (isPlaying) {
      _ticker ??= Timer.periodic(_every, (_) => _tick());
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
    _frozen = _room.livePosition;
    _heard?.complete();
    _heard = null;
    notifyListeners();
    _positions.add(position);
  }

  void _stop() {
    _ticker?.cancel();
    _ticker = null;
  }

  void _tick() {
    final now = _frozen = position;
    _positions.add(now);
    final entry = _room._lineup.firstOrNull;
    if (entry == null || entry.song.borrowed || _counted == entry.room.id) {
      return;
    }
    const cap = Duration(seconds: 30);
    final half = duration ~/ 2;
    if (now < (half > Duration.zero && half < cap ? half : cap)) return;
    _counted = entry.room.id;
    _room.recordPlay(entry.song.id).ignore();
  }

  @override
  Song? get current =>
      _session?.state.song == null ? null : _room._lineup.firstOrNull?.song;

  @override
  List<Song> get queue =>
      List.unmodifiable([for (final e in _room._lineup) e.song]);

  @override
  bool get isPlaying => !_room.hushed && (_session?.state.running ?? false);

  @override
  bool get ended => _session?.state.ended ?? false;

  @override
  Duration get position => _room.hushed ? _frozen : _room.livePosition;

  @override
  Duration get duration =>
      Duration(milliseconds: _session?.state.song?.ms ?? 0);

  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  int get revision => _revision;

  @override
  bool get remote => !(_session?.hosting ?? true);

  @override
  bool get mayLead => _session?.mayLead ?? false;

  @override
  bool get mayJump => mayLead;

  @override
  bool mayRemove(Song song) {
    final entry = _room.entryOf(song);
    return entry != null &&
        entry.room.id != _session?.state.song?.id &&
        _room.mayDrop(entry);
  }

  @override
  Future<void> play() async {
    final session = _session;
    if (session == null) return;
    if (_room.hushed) _room._unhush();
    if (session.state.running) return;
    if (session.mayLead) return session.lead('play');
    _room._tell(_room._l.roomReturning, Icons.wifi_off_rounded);
  }

  @override
  Future<void> pause() async {
    final session = _session;
    if (session == null || !isPlaying) return;
    if (session.mayLead) return session.lead('pause');
    _room._hush();
  }

  @override
  Future<void> next() async => _session?.lead('next');

  @override
  Future<void> seek(Duration position) async {
    _session?.lead('seek', position.inMicroseconds);
    if (!remote) return;
    final heard = _heard ??= Completer<void>();
    await heard.future.timeout(_answerIn, onTimeout: () {});
  }

  @override
  Future<void> jumpTo(int index) async {
    final lineup = _room._lineup;
    if (index < 1 || index >= lineup.length) return;
    _session?.jump(lineup[index].room.id);
  }

  @override
  void removeAt(int index) {
    final lineup = _room._lineup;
    if (index < 1 || index >= lineup.length) return;
    _room.drop(lineup[index]);
  }

  @override
  Future<void> offer(List<Song> songs) => _room.share(songs);

  @override
  void dispose() {
    _disposed = true;
    _stop();
    _positions.close();
    super.dispose();
  }
}
