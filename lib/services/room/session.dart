import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'clock.dart';
import 'state.dart';
import 'wire.dart';

const roomApp = 'foryou-room';
const roomVersion = 3;
const roomPort = 47810;
const hostId = 'host';

enum RoomDeed { play, pause, next, seek, jump }

List<RoomSong> takeTurns(List<RoomSong> songs, String? last) {
  final lines = <String, List<RoomSong>>{};
  for (final song in songs) {
    (lines[song.owner] ??= []).add(song);
  }
  if (lines.remove(last) case final line?) lines[last!] = line;
  return [
    for (var turn = 0; turn < songs.length; turn++)
      for (final line in lines.values)
        if (turn < line.length) line[turn],
  ];
}

class RoomGoods {
  RoomGoods({required this.song, required this.path, this.art, this.words});

  final RoomSong song;
  final String path;
  final Future<Uint8List?> Function()? art;
  final Future<Uint8List?> Function()? words;
  int born = Local.now;
}

class _Chunks {
  static const _most = 96;

  final _kept = <String, Future<Uint8List>>{};
  String? pinned;

  Future<Uint8List> get(String key, Future<Uint8List> Function() fetch) {
    final old = _kept.remove(key);
    if (old != null) return _kept[key] = old;
    final fresh = _kept[key] = fetch();
    fresh
        .then(
          (_) {},
          onError: (_) {
            if (identical(_kept[key], fresh)) _kept.remove(key);
          },
        )
        .ignore();
    if (_kept.length > _most) {
      final pinned = this.pinned;
      final oldest = _kept.keys.firstWhere(
        (k) => pinned == null || !k.startsWith(pinned),
        orElse: () => _kept.keys.first,
      );
      _kept.remove(oldest);
    }
    return fresh;
  }

  void clear() => _kept.clear();
}

abstract class RoomSession {
  RoomSession(String name) : name = cleanName(name);

  static const _unclaimed = 30 * 1000 * 1000;

  final String name;
  final shelf = <String, RoomGoods>{};
  final _chunks = _Chunks();
  RoomState _state = const RoomState();
  List<RoomSong> _queue = const [];
  List<RoomMember> _members = const [];

  void Function()? onChange;
  void Function(RoomState state)? onState;
  void Function()? onEnd;
  void Function(RoomMember who, RoomDeed deed)? onDeed;

  bool listening = false;

  String get me;

  String get room;

  RoomClock get clock;

  bool get hosting;

  bool get away => false;

  RoomBye? get bye => null;

  RoomState get state => _state;

  List<RoomSong> get queue => _queue;

  List<RoomMember> get members => _members;

  bool get mayLead => _state.song != null && !away;

  bool mayDrop(RoomSong song) => hosting || song.owner == me;

  RoomSong? songOf(String id) {
    if (_state.song?.id == id) return _state.song;
    for (final song in _queue) {
      if (song.id == id) return song;
    }
    return null;
  }

  RoomMember? memberOf(String id) {
    for (final member in _members) {
      if (member.id == id) return member;
    }
    return null;
  }

  String? fileOf(RoomSong song) =>
      song.owner == me ? shelf[song.id]?.path : null;

  void share(List<RoomGoods> goods);

  void drop(List<String> songs);

  void jump(String song);

  void lead(String what, [int? value]);

  void ready(int version);

  void failed(int version);

  void ended(int version);

  Future<void> close();

  Future<Uint8List> _ask(RoomSong song, RoomPart part, int from, int to);

  Future<Uint8List> read(
    RoomSong song,
    int from,
    int to, [
    RoomPart part = RoomPart.audio,
  ]) => song.owner == me
      ? _own(song.id, part, from, to)
      : _chunks.get('${song.id}/${part.index}/$from/$to', () async {
          final bytes = await _ask(song, part, from, to);
          final least = part == RoomPart.audio ? to - from : 0;
          if (bytes.length < least || bytes.length > to - from) {
            throw const FileSystemException('short');
          }
          return bytes;
        });

  Future<Uint8List?> whole(RoomSong song, RoomPart part) async {
    final most = part == RoomPart.cover
        ? RoomSong.largestArt
        : RoomSong.largestWords;
    final out = BytesBuilder(copy: false);
    while (out.length <= most) {
      final at = out.length;
      final bytes = await read(song, at, at + chunkBytes, part);
      out.add(bytes);
      if (bytes.length < chunkBytes) {
        return out.isEmpty ? null : out.takeBytes();
      }
    }
    return null;
  }

  Future<Uint8List> _own(String id, RoomPart part, int from, int to) async {
    final goods = shelf[id];
    if (goods == null) throw const FileSystemException('unknown');
    if (part != RoomPart.audio) {
      final load = part == RoomPart.cover ? goods.art : goods.words;
      final bytes = await load?.call() ?? Uint8List(0);
      if (from > bytes.length) throw const FileSystemException('unknown');
      return Uint8List.sublistView(bytes, from, math.min(to, bytes.length));
    }
    final file = await File(goods.path).open();
    try {
      await file.setPosition(from);
      return await file.read(to - from);
    } finally {
      await file.close();
    }
  }

  void _tidy() {
    _chunks.pinned = _queue.firstOrNull?.id;
    if (shelf.isEmpty) return;
    final old = Local.now - _unclaimed;
    shelf.removeWhere(
      (id, goods) => songOf(id) == null && (hosting || goods.born < old),
    );
  }
}

class Knock {
  Knock._(this.id, this.name, this._from, this._link, this._answer);

  final int id;
  final String name;
  final String _from;
  final RoomLink _link;
  final void Function(bool yes) _answer;

  bool get waiting => !_link.closed;

  void accept() => _answer(true);

  void refuse() => _answer(false);
}

class RoomHost extends RoomSession {
  RoomHost._(super.name, this._door) {
    _members = [RoomMember(id: me, name: name)];
    _door.listen(_arrive, onError: (_) {});
  }

  static Future<RoomHost> open(String name, {int port = roomPort}) async {
    ServerSocket door;
    try {
      door = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    } on SocketException {
      if (port == 0) rethrow;
      door = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    }
    return RoomHost._(name, door);
  }

  static const mostPeople = 8;
  static const mostEach = 60;
  static const mostQueued = mostPeople * mostEach;
  static const batch = 100;
  static const _mostStrangers = 16;
  static const _manners = Duration(seconds: 6);
  static const _patience = Duration(seconds: 8);
  static const grace = Duration(seconds: 40);
  static const _count = 900 * 1000;
  static const _tail = Duration(seconds: 6);
  static const _longTail = Duration(seconds: 45);
  static const _refusals = 2;
  static const _knocksEach = 2;

  final ServerSocket _door;
  final _strangers = <RoomLink>{};
  final _links = <String, RoomLink>{};
  final _known = <String, Set<String>>{};
  final _passes = <String, String>{};
  final _graces = <String, Timer>{};
  final _refused = <String, int>{};
  final _knocks = <Knock>[];
  final _awaiting = <String>{};
  final _broken = <String>{};
  Timer? _giveUp;
  Timer? _end;
  int _nextKnock = 1;
  bool _closed = false;

  Map<String, Object?> Function()? card;
  void Function(RoomSong song)? onUnplayable;

  int get port => _door.port;

  List<Knock> get knocks => List.unmodifiable(_knocks);

  @override
  bool get hosting => true;

  @override
  String get me => hostId;

  @override
  String get room => name;

  @override
  final clock = RoomClock(leads: true);

  void _arrive(Socket socket) {
    if (_closed || _strangers.length >= _mostStrangers) {
      socket.destroy();
      return;
    }
    final String from;
    try {
      from = socket.remoteAddress.address;
    } on Object {
      socket.destroy();
      return;
    }
    final link = RoomLink(socket);
    if (link.closed) return;
    _strangers.add(link);
    final rude = Timer(_manners, link.close);
    link
      ..onClosed = () {
        rude.cancel();
        _strangers.remove(link);
      }
      ..onMessage = (message) {
        link.onMessage = null;
        if (message['app'] != roomApp) {
          link.close(RoomBye.refused);
        } else if (message['t'] == 'look') {
          link.send({'t': 'card', ...?card?.call()});
        } else if (message['t'] != 'hello') {
          link.close(RoomBye.refused);
        } else {
          rude.cancel();
          _strangers.remove(link);
          _greet(link, from, message);
        }
      };
  }

  void _greet(RoomLink link, String from, Map<String, Object?> message) {
    final name = message['name'];
    if (message['v'] != roomVersion) return link.close(RoomBye.version);
    if (name is! String) return link.close(RoomBye.refused);
    final back = _passes[message['pass']];
    if (back != null && memberOf(back) != null) return _adopt(back, link);
    final pending = _knocks.where((k) => k._from == from).length;
    if ((_refused[from] ?? 0) >= _refusals || pending >= _knocksEach) {
      return link.close(RoomBye.refused);
    }
    if (_members.length + _knocks.length >= mostPeople) {
      return link.close(RoomBye.full);
    }
    late final Knock knock;
    knock = Knock._(_nextKnock++, cleanName(name), from, link, (yes) {
      if (!_knocks.remove(knock)) return;
      if (yes && !link.closed) {
        _welcome(knock.name, link);
      } else {
        if (!yes) _refused[from] = (_refused[from] ?? 0) + 1;
        link.close(RoomBye.refused);
        onChange?.call();
      }
    });
    _knocks.add(knock);
    link
      ..onClosed = () {
        if (_knocks.remove(knock)) onChange?.call();
      }
      ..send({'t': 'wait', 'room': this.name});
    onChange?.call();
  }

  void _welcome(String name, RoomLink link) {
    final id = token(8);
    _passes[token(24)] = id;
    _members = [..._members, RoomMember(id: id, name: name)];
    _adopt(id, link);
  }

  void _adopt(String id, RoomLink link) {
    _graces.remove(id)?.cancel();
    final old = _links[id];
    _links[id] = link;
    old?.close();
    _members = [for (final m in _members) m.id == id ? m.gone(false) : m];
    final pass = _passes.entries.firstWhere((e) => e.value == id).key;
    _known.remove(id);
    link
      ..trusted = true
      ..onMessage = ((message) => _hear(id, link, message))
      ..onFetch = _lend
      ..onClosed = (() => _gone(id, link))
      ..send({'t': 'welcome', 'id': id, 'room': room, 'pass': pass});
    _sendQueue(id, link);
    link.send({'t': 'state', 'state': _state.toJson()});
    _tellMembers();
  }

  void _gone(String id, RoomLink link) {
    if (_closed || !identical(_links[id], link)) return;
    _links.remove(id);
    if (!link.lost) return _forget(id);
    _members = [for (final m in _members) m.id == id ? m.gone(true) : m];
    _graces[id] = Timer(grace, () => _forget(id));
    _mark(id, _state.version);
    _tellMembers();
  }

  void _forget(String id) {
    _graces.remove(id)?.cancel();
    _known.remove(id);
    _passes.removeWhere((_, member) => member == id);
    _members = [
      for (final m in _members)
        if (m.id != id) m,
    ];
    final before = _queue.length;
    _queue = [
      for (final song in _queue)
        if (song.owner != id) song,
    ];
    _tellMembers();
    if (_queue.length != before) _tellQueue();
    if (_state.song?.owner == id) {
      _next();
    } else {
      _mark(id, _state.version);
    }
  }

  void remove(String id) {
    if (id == me) return;
    final link = _links.remove(id);
    _forget(id);
    link?.close(RoomBye.removed);
  }

  Future<Uint8List> _lend(String id, RoomPart part, int from, int to) {
    final song = songOf(id);
    final soon =
        song != null &&
        (song.id == _state.song?.id || song.id == _queue.firstOrNull?.id);
    if (song == null || (part == RoomPart.audio && !soon)) {
      return Future.error(const FileSystemException('unknown'));
    }
    return read(song, from, to, part);
  }

  @override
  Future<Uint8List> _ask(RoomSong song, RoomPart part, int from, int to) =>
      _links[song.owner]?.fetch(song.id, part, from, to) ??
      Future.error(const LinkClosed());

  void _hear(String id, RoomLink link, Map<String, Object?> message) {
    final version = message['v'];
    final song = message['song'];
    final songs = message['songs'];
    final value = message['value'];
    switch (message['t']) {
      case 'ping':
        link.send({'t': 'pong', 'a': message['a'], 'b': clock.now});
      case 'ready' when version is int:
        _mark(id, version);
      case 'failed' when version is int:
        _fail(id, version);
      case 'ended' when version is int:
        _finish(id, version);
      case 'share':
        _accept(id, RoomSong.readAll(songs, owner: id, most: batch));
      case 'drop' when songs is List:
        _drop(id, {...songs.take(mostEach + 1).whereType<String>()});
      case 'lead' when song == _state.song?.id:
        final what = message['what'];
        if (what is String) _lead(id, what, value is int ? value : null);
      case 'jump' when song is String:
        _jump(id, song);
    }
  }

  void _tell(Map<String, Object?> message) {
    for (final link in _links.values.toList()) {
      link.send(message);
    }
  }

  void _note(String id, RoomDeed deed) {
    final who = memberOf(id);
    if (who == null) return;
    for (final MapEntry(key: to, value: link) in _links.entries.toList()) {
      if (to != id) link.send({'t': 'deed', 'who': id, 'deed': deed.name});
    }
    if (id != me) onDeed?.call(who, deed);
  }

  void _tellMembers() {
    _tell({
      't': 'people',
      'people': [for (final m in _members) m.toJson()],
    });
    onChange?.call();
  }

  void _sendQueue(String id, RoomLink link) {
    final known = _known[id] ?? const {};
    final fresh = [
      for (final song in _queue)
        if (!known.contains(song.id)) song.toJson(),
    ];
    for (var at = 0; at < fresh.length; at += batch) {
      link.send({'t': 'songs', 'songs': fresh.skip(at).take(batch).toList()});
    }
    final ids = [for (final song in _queue) song.id];
    link.send({'t': 'queue', 'songs': ids});
    if (identical(_links[id], link)) _known[id] = ids.toSet();
  }

  void _tellQueue() {
    _queue = takeTurns(_queue, _state.song?.owner);
    for (final MapEntry(key: id, value: link) in _links.entries.toList()) {
      _sendQueue(id, link);
    }
    _tidy();
    onChange?.call();
  }

  void _set(RoomState state) {
    _state = state.numbered(_state.version + 1);
    _arm();
    _tell({'t': 'state', 'state': _state.toJson()});
    _tidy();
    onState?.call(_state);
    onChange?.call();
  }

  @override
  set listening(bool value) {
    if (value == super.listening) return;
    super.listening = value;
    _arm();
  }

  void _arm() {
    _end?.cancel();
    final song = _state.song;
    if (_state.playing && song != null && song.ms > 0) {
      final version = _state.version;
      final left = song.ms * 1000 - _state.position + _state.at - clock.now;
      _end = Timer(
        Duration(microseconds: math.max(0, left)) +
            (listening ? _longTail : _tail),
        () {
          if (_state.version == version) _next();
        },
      );
    }
  }

  void _settle() {
    _giveUp?.cancel();
    _awaiting.clear();
    _broken.clear();
  }

  void _prepare(RoomSong song) {
    _settle();
    _awaiting.addAll([
      for (final m in _members)
        if (!m.away) m.id,
    ]);
    _giveUp = Timer(_patience, _begin);
    _set(RoomState(song: song, waiting: true, at: clock.now));
  }

  void _mark(String id, int version) {
    if (!_state.waiting || version != _state.version) return;
    if (_awaiting.remove(id) && _awaiting.isEmpty) _begin();
  }

  void _fail(String id, int version) {
    if (!_state.waiting || version != _state.version) return;
    _broken.add(id);
    _mark(id, version);
  }

  void _begin() {
    final song = _state.song;
    if (song == null || !_state.waiting) return;
    final present = [
      for (final m in _members)
        if (!m.away) m.id,
    ];
    final broken = present.every(_broken.contains);
    _settle();
    if (broken) {
      onUnplayable?.call(song);
      _state = const RoomState().numbered(_state.version);
      return _next();
    }
    _set(RoomState(song: song, playing: true, at: clock.now + _count));
  }

  void _next() {
    _settle();
    if (_queue.isNotEmpty) {
      final song = _queue.first;
      _queue = _queue.sublist(1);
      _prepare(song);
      _tellQueue();
      return;
    }
    final last = _state.song;
    final stays = last != null && memberOf(last.owner) != null;
    _set(RoomState(song: stays ? last : null, ended: stays, at: clock.now));
  }

  void _finish(String id, int version) {
    if (version != _state.version || !_state.playing) return;
    if (id == me || id == _state.song?.owner) _next();
  }

  void _accept(String id, List<RoomSong> songs) {
    var own = _queue.where((s) => s.owner == id).length;
    final added = <RoomSong>[];
    for (final song in songs) {
      if (own >= mostEach) break;
      if (songOf(song.id) != null) continue;
      added.add(song);
      own++;
    }
    if (added.isEmpty) return;
    _queue = [..._queue, ...added];
    final song = _state.song;
    if (song == null || _state.ended) {
      _next();
    } else {
      _tellQueue();
    }
  }

  void _drop(String id, Set<String> songs) {
    final left = [
      for (final song in _queue)
        if (!songs.contains(song.id) || (id != me && song.owner != id)) song,
    ];
    if (left.length != _queue.length) {
      _queue = left;
      _tellQueue();
    }
    final song = _state.song;
    if (song == null || !songs.contains(song.id)) return;
    if (id != me && id != song.owner) return;
    if (_queue.isNotEmpty) return _next();
    _settle();
    _set(RoomState(at: clock.now));
  }

  void _lead(String id, String what, int? value) {
    final song = _state.song;
    if (song == null) return;
    final now = clock.now;
    switch (what) {
      case 'play':
        if (_state.running) return;
        if (_state.ended) {
          _prepare(song);
          return _note(id, RoomDeed.play);
        }
        _set(
          RoomState(
            song: song,
            playing: true,
            position: _state.position,
            at: now + _count,
          ),
        );
        _note(id, RoomDeed.play);
      case 'pause':
        if (!_state.running) return;
        final position = _state.positionAt(now);
        _settle();
        _set(RoomState(song: song, position: position, at: now));
        _note(id, RoomDeed.pause);
      case 'next':
        _next();
        _note(id, RoomDeed.next);
      case 'seek' when value != null:
        if (_state.waiting) return;
        final most = math.max(0, song.ms * 1000 - 1000 * 1000);
        final position = value.clamp(0, song.ms > 0 ? most : 1 << 50);
        _set(
          RoomState(
            song: song,
            playing: _state.playing,
            position: position,
            at: _state.playing ? now + _count : now,
          ),
        );
        _note(id, RoomDeed.seek);
    }
  }

  @override
  void ready(int version) => _mark(me, version);

  @override
  void failed(int version) => _fail(me, version);

  @override
  void ended(int version) => _finish(me, version);

  @override
  void share(List<RoomGoods> goods) {
    for (final item in goods) {
      shelf[item.song.id] = item;
    }
    _accept(me, [for (final item in goods) item.song]);
    _tidy();
  }

  @override
  void drop(List<String> songs) => _drop(me, songs.toSet());

  @override
  void jump(String song) => _jump(me, song);

  void _jump(String id, String song) {
    final at = _queue.indexWhere((s) => s.id == song);
    if (at < 0) return;
    final picked = _queue[at];
    _queue = [..._queue]..removeAt(at);
    _prepare(picked);
    _tellQueue();
    _note(id, RoomDeed.jump);
  }

  @override
  void lead(String what, [int? value]) => _lead(me, what, value);

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _settle();
    _end?.cancel();
    for (final timer in _graces.values) {
      timer.cancel();
    }
    _graces.clear();
    final links = [
      for (final knock in _knocks) knock._link,
      ..._links.values,
      ..._strangers,
    ];
    for (final link in links) {
      link.close(RoomBye.closed);
    }
    _links.clear();
    _strangers.clear();
    _chunks.clear();
    await _door.close();
    await Future.wait([for (final link in links) link.parted]);
  }
}

class RoomRefused implements Exception {
  const RoomRefused([this.why]);

  final RoomBye? why;

  @override
  String toString() => 'RoomRefused($why)';
}

class RoomAsk {
  RoomAsk(this.name, this.host, this.port) {
    answer.ignore();
    unawaited(_run());
  }

  static const _dial = Duration(seconds: 6);
  static const _patience = Duration(minutes: 3);

  final String name;
  final String host;
  final int port;
  final _done = Completer<RoomGuest>();
  RoomLink? _link;
  bool _cancelled = false;

  void Function(String room)? onWait;

  Future<RoomGuest> get answer => _done.future;

  void _fail(RoomBye? why) {
    if (!_done.isCompleted) _done.completeError(RoomRefused(why));
  }

  static Future<RoomLink> dial(String host, int port) async {
    final socket = await Socket.connect(host, port, timeout: _dial);
    return RoomLink(socket)..trusted = true;
  }

  static Map<String, Object?> hello(String name, [String? pass]) => {
    't': 'hello',
    'app': roomApp,
    'v': roomVersion,
    'name': cleanName(name),
    'pass': ?pass,
  };

  Future<void> _run() async {
    final RoomLink link;
    try {
      link = await dial(host, port);
    } on Object {
      return _fail(null);
    }
    if (_cancelled) return link.close();
    _link = link;
    final tired = Timer(_patience, () {
      _fail(RoomBye.refused);
      link.close();
    });
    link
      ..onClosed = () {
        tired.cancel();
        _fail(link.bye);
      }
      ..onMessage = (message) {
        final room = message['room'];
        if (message['t'] == 'wait' && room is String) {
          onWait?.call(cleanName(room));
          return;
        }
        final guest = RoomGuest._from(message, name, host, port, link);
        if (guest == null) return;
        tired.cancel();
        _done.complete(guest);
      }
      ..send(hello(name));
  }

  void cancel() {
    _cancelled = true;
    _fail(RoomBye.done);
    _link?.close();
  }
}

class RoomGuest extends RoomSession {
  RoomGuest._(
    super.name,
    this.me,
    this.room,
    this._pass,
    this.host,
    this.port,
    RoomLink link,
  ) {
    _adopt(link);
    _pings = Timer.periodic(const Duration(seconds: 2), (_) => _burst());
  }

  static RoomGuest? _from(
    Map<String, Object?> message,
    String name,
    String host,
    int port,
    RoomLink link,
  ) {
    final id = message['id'];
    final room = message['room'];
    final pass = message['pass'];
    if (message['t'] != 'welcome' || id is! String || id.length > 32) {
      return null;
    }
    return RoomGuest._(
      name,
      id,
      cleanName(room is String ? room : ''),
      pass is String && pass.length <= 64 ? pass : '',
      host,
      port,
      link,
    );
  }

  static const _burstSize = 6;
  static const _burstGap = Duration(milliseconds: 35);
  static const _again = Duration(milliseconds: 1500);

  @override
  final String me;

  @override
  final String room;

  final String host;
  final int port;
  final String _pass;
  final _heard = <String, RoomSong>{};
  RoomLink? _link;
  Timer? _pings;
  bool _closed = false;
  RoomBye? _bye;

  @override
  bool get hosting => false;

  @override
  bool get away => _link == null;

  @override
  RoomBye? get bye => _bye;

  @override
  final clock = RoomClock();

  void _adopt(RoomLink link) {
    _link = link
      ..onMessage = _hear
      ..onFetch = _own
      ..onClosed = (() => _cut(link));
    unawaited(_burst());
  }

  void _cut(RoomLink link) {
    if (_closed || !identical(_link, link)) return;
    _link = null;
    if (!link.lost) return _over(link.bye);
    onChange?.call();
    unawaited(_return());
  }

  void _over(RoomBye? why) {
    if (_closed) return;
    _closed = true;
    _bye = why;
    _pings?.cancel();
    _chunks.clear();
    onEnd?.call();
  }

  Future<void> _return() async {
    final give = Stopwatch()..start();
    while (!_closed && give.elapsed < RoomHost.grace) {
      final RoomLink link;
      try {
        link = await RoomAsk.dial(host, port);
      } on Object {
        await Future<void>.delayed(_again);
        continue;
      }
      final answer = Completer<bool>();
      link
        ..onClosed = () {
          if (!answer.isCompleted) answer.complete(false);
        }
        ..onMessage = (message) {
          if (message['t'] == 'wait') link.close();
          if (message['t'] != 'welcome' || message['id'] != me) return;
          if (_closed) return link.close();
          _adopt(link);
          answer.complete(true);
        }
        ..send(RoomAsk.hello(name, _pass));
      final back = await answer.future.timeout(
        RoomAsk._dial,
        onTimeout: () => false,
      );
      if (back) {
        onChange?.call();
        onState?.call(_state);
        return;
      }
      link
        ..onClosed = null
        ..close();
      if (link.bye != null) break;
      await Future<void>.delayed(_again);
    }
    _over(null);
  }

  Future<void> _burst() async {
    for (var i = 0; i < _burstSize; i++) {
      if (i > 0) await Future<void>.delayed(_burstGap);
      _link?.send({'t': 'ping', 'a': Local.now});
    }
  }

  void _hear(Map<String, Object?> message) {
    switch (message['t']) {
      case 'pong':
        final received = Local.now;
        final sent = message['a'];
        final remote = message['b'];
        if (sent is int && remote is int) {
          clock.add(sent: sent, remote: remote, received: received);
        }
      case 'state':
        final state = RoomState.read(message['state']);
        if (state == null || state.version < _state.version) return;
        final same = state.version == _state.version;
        _state = state;
        _line(_queue);
        if (!same) onState?.call(state);
        onChange?.call();
      case 'songs':
        final fresh = message['songs'];
        for (final song in RoomSong.readAll(fresh, most: RoomHost.batch)) {
          if (_heard.length < RoomHost.mostQueued * 2) _heard[song.id] = song;
        }
      case 'queue':
        final songs = message['songs'];
        if (songs is! List) return;
        final ids = songs.take(RoomHost.mostQueued).whereType<String>().toSet();
        _heard.removeWhere((id, _) => !ids.contains(id));
        _line([for (final id in ids) ?_heard[id]]);
        onChange?.call();
      case 'deed':
        final who = message['who'];
        final deed = RoomDeed.values.asNameMap()[message['deed']];
        final member = who is String ? memberOf(who) : null;
        if (member != null && deed != null) onDeed?.call(member, deed);
      case 'people':
        final people = message['people'];
        if (people is! List) return;
        _members = [
          for (final p in people.take(RoomHost.mostPeople)) ?RoomMember.read(p),
        ];
        onChange?.call();
    }
  }

  void _line(List<RoomSong> songs) {
    final now = _state.song?.id;
    _queue = [
      for (final song in songs)
        if (song.id != now) song,
    ];
    _tidy();
  }

  void _say(Map<String, Object?> message) => _link?.send(message);

  @override
  Future<Uint8List> _ask(RoomSong song, RoomPart part, int from, int to) =>
      _link?.fetch(song.id, part, from, to) ?? Future.error(const LinkClosed());

  @override
  void ready(int version) => _say({'t': 'ready', 'v': version});

  @override
  void failed(int version) => _say({'t': 'failed', 'v': version});

  @override
  void ended(int version) {
    if (_state.song?.owner == me) _say({'t': 'ended', 'v': version});
  }

  @override
  void share(List<RoomGoods> goods) {
    for (final item in goods) {
      shelf[item.song.id] = item..born = Local.now;
    }
    _say({
      't': 'share',
      'songs': [
        for (final item in goods.take(RoomHost.batch)) item.song.toJson(),
      ],
    });
  }

  @override
  void drop(List<String> songs) => _say({'t': 'drop', 'songs': songs});

  @override
  void jump(String song) => _say({'t': 'jump', 'song': song});

  @override
  void lead(String what, [int? value]) => _say({
    't': 'lead',
    'what': what,
    'song': _state.song?.id,
    'value': ?value,
  });

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _pings?.cancel();
    _chunks.clear();
    final link = _link;
    _link = null;
    link?.close();
    await link?.parted;
  }
}

Future<Map<String, Object?>?> lookInside(String host, int port) async {
  final RoomLink link;
  try {
    link = await RoomAsk.dial(host, port);
  } on Object {
    return null;
  }
  final card = Completer<Map<String, Object?>?>();
  link
    ..onClosed = () {
      if (!card.isCompleted) card.complete(null);
    }
    ..onMessage = (message) {
      if (message['t'] != 'card' || card.isCompleted) return;
      card.complete(message);
    }
    ..send({'t': 'look', 'app': roomApp});
  final found = await card.future.timeout(
    const Duration(seconds: 5),
    onTimeout: () => null,
  );
  link.close();
  return found;
}

Uint8List? artOfCard(Map<String, Object?> card, {int most = 96 * 1024}) {
  final art = card['art'];
  if (art is! String || art.length > most * 4 ~/ 3 + 4) return null;
  try {
    return base64.decode(art);
  } on FormatException {
    return null;
  }
}
