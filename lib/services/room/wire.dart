import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'clock.dart';

const chunkBytes = 64 * 1024;

enum RoomBye { done, closed, refused, full, version, removed }

enum RoomPart { audio, cover, words }

typedef PartReader =
    Future<Uint8List> Function(String song, RoomPart part, int from, int to);

String token([int length = 16]) {
  const letters = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final random = math.Random.secure();
  return [
    for (var i = 0; i < length; i++) letters[random.nextInt(letters.length)],
  ].join();
}

class LinkClosed implements Exception {
  const LinkClosed();
}

enum _Kind { beat, text, chunk, refusal, bye }

class RoomLink {
  RoomLink(this._socket) {
    _socket.done.ignore();
    try {
      _socket.setOption(SocketOption.tcpNoDelay, true);
    } on Object {
      _lost();
    }
    _limitUnsent();
    _socket.listen(
      _receive,
      onDone: _lost,
      onError: (_) => _lost(),
      cancelOnError: true,
    );
    _pulse = Timer.periodic(beat, (_) => _check());
  }

  static const beat = Duration(seconds: 3);
  static const silence = Duration(seconds: 12);
  static const patience = Duration(seconds: 12);
  static const farewell = Duration(seconds: 1);
  static const strangerText = 2 * 1024;
  static const longestText = 512 * 1024;
  static const _head = 5;
  static const _mostWaiting = 4 * 1024 * 1024;
  static const _mostServed = 24;
  static const _mostReplies = 48;
  static const _unsentLimitOption = 25;
  static const _mostUnsent = 16 * 1024;

  final Socket _socket;
  final _header = Uint8List(_head);
  final _urgent = ListQueue<Uint8List>();
  final _bulk = ListQueue<Uint8List>();
  final _asked = <int, Completer<Uint8List>>{};
  late final Timer _pulse;
  int _filled = 0;
  Uint8List? _body;
  int _kind = 0;
  int _next = 1;
  int _serving = 0;
  int _waiting = 0;
  int _heard = Local.now;
  bool _pumping = false;
  bool _closed = false;
  bool _leaving = false;
  bool _gone = false;
  Completer<void>? _parting;
  bool trusted = false;
  RoomBye? _bye;

  void Function(Map<String, Object?> message)? onMessage;
  PartReader? onFetch;
  void Function()? onClosed;

  bool get closed => _closed;

  RoomBye? get bye => _bye;

  bool get lost => _closed && !_leaving && _bye == null;

  Future<void> get parted =>
      _gone ? Future.value() : (_parting ??= Completer<void>()).future;

  void _limitUnsent() {
    if (!Platform.isAndroid && !Platform.isLinux) return;
    try {
      _socket.setRawOption(
        RawSocketOption.fromInt(
          RawSocketOption.levelTcp,
          _unsentLimitOption,
          _mostUnsent,
        ),
      );
    } on Object {
      return;
    }
  }

  static Uint8List frame(int kind, List<int> body) {
    final out = Uint8List(_head + body.length);
    ByteData.sublistView(out).setUint32(0, body.length);
    out[4] = kind;
    out.setRange(_head, out.length, body);
    return out;
  }

  void send(Map<String, Object?> message) {
    if (_closed) return;
    final bytes = frame(_Kind.text.index, utf8.encode(jsonEncode(message)));
    if (_waiting + bytes.length > _mostWaiting) return _lost();
    _waiting += bytes.length;
    _urgent.add(bytes);
    unawaited(_pump());
  }

  Future<Uint8List> fetch(String song, RoomPart part, int from, int to) {
    if (_closed) return Future.error(const LinkClosed());
    final id = _next++;
    final done = Completer<Uint8List>();
    _asked[id] = done;
    send({
      't': 'get',
      'id': id,
      'song': song,
      'part': part.name,
      'from': from,
      'to': to,
    });
    return done.future.timeout(
      patience,
      onTimeout: () {
        _asked.remove(id);
        throw TimeoutException('room fetch', patience);
      },
    );
  }

  void close([RoomBye why = RoomBye.done]) {
    if (_closed) return;
    _leaving = true;
    _bulk.clear();
    _urgent
      ..clear()
      ..add(frame(_Kind.bye.index, [why.index]));
    _end();
    unawaited(_pump());
    Timer(farewell, () {
      _socket.destroy();
      _part();
    });
  }

  void _part() {
    if (_gone) return;
    _gone = true;
    _parting?.complete();
  }

  void _lost() {
    _end();
    if (_leaving) return;
    _socket.destroy();
    _part();
  }

  void _end() {
    if (_closed) return;
    _closed = true;
    _pulse.cancel();
    for (final done in _asked.values) {
      done.future.ignore();
      done.completeError(const LinkClosed());
    }
    _asked.clear();
    onClosed?.call();
  }

  void _check() {
    if (Local.now - _heard > silence.inMicroseconds) return _lost();
    if (_urgent.isEmpty) _urgent.add(frame(_Kind.beat.index, const []));
    unawaited(_pump());
  }

  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    try {
      while (_urgent.isNotEmpty || _bulk.isNotEmpty) {
        if (_urgent.isNotEmpty) {
          final bytes = _urgent.removeFirst();
          _waiting = math.max(0, _waiting - bytes.length);
          _socket.add(bytes);
        } else {
          _socket.add(_bulk.removeFirst());
        }
        await _socket.flush();
      }
      if (_leaving) {
        _part();
        await _socket.close();
      }
    } on Object {
      _lost();
      _part();
    } finally {
      _pumping = false;
    }
  }

  int _limit(int kind) => switch (kind) {
    0 => 0,
    1 => trusted ? longestText : strangerText,
    2 when trusted => chunkBytes + 4,
    _ => 64,
  };

  void _receive(Uint8List data) {
    if (_closed) return;
    _heard = Local.now;
    var at = 0;
    while (at < data.length && !_closed) {
      final body = _body;
      if (body == null) {
        _header[_filled++] = data[at++];
        if (_filled < _head) continue;
        _filled = 0;
        _kind = _header[4];
        final length = ByteData.sublistView(_header).getUint32(0);
        if (length > _limit(_kind)) return _lost();
        if (length == 0) {
          _take(_kind, Uint8List(0));
        } else {
          _body = Uint8List(length);
        }
        continue;
      }
      final count = math.min(data.length - at, body.length - _filled);
      body.setRange(_filled, _filled + count, data, at);
      at += count;
      _filled += count;
      if (_filled < body.length) continue;
      _filled = 0;
      _body = null;
      _take(_kind, body);
    }
  }

  void _take(int kind, Uint8List body) {
    switch (kind) {
      case 1:
        _read(body);
      case 2 || 3 when body.length >= 4:
        final done = _asked.remove(ByteData.sublistView(body).getUint32(0));
        if (done == null) return;
        if (kind == 2) {
          done.complete(Uint8List.sublistView(body, 4));
        } else {
          done.completeError(const FileSystemException('refused'));
        }
      case 4 when body.isNotEmpty:
        final why = body.first;
        _bye = why < RoomBye.values.length ? RoomBye.values[why] : RoomBye.done;
        _end();
        _socket.destroy();
        _part();
    }
  }

  void _read(Uint8List body) {
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(body));
    } on FormatException {
      return;
    }
    if (json is! Map<String, Object?>) return;
    if (json['t'] == 'get') {
      unawaited(_serve(json));
    } else {
      onMessage?.call(json);
    }
  }

  Future<void> _serve(Map<String, Object?> json) async {
    final id = json['id'];
    final song = json['song'];
    final from = json['from'];
    final to = json['to'];
    final part = RoomPart.values.asNameMap()[json['part']];
    if (id is! int || id < 0 || id > 0xFFFFFFFF) return;
    if (_bulk.length >= _mostReplies) return _lost();
    Uint8List? bytes;
    if (_serving + _bulk.length < _mostServed &&
        part != null &&
        song is String &&
        from is int &&
        to is int &&
        from >= 0 &&
        to > from &&
        to - from <= chunkBytes) {
      _serving++;
      try {
        bytes = await onFetch?.call(song, part, from, to);
      } on Object {
        bytes = null;
      } finally {
        _serving--;
      }
    }
    if (_closed) return;
    final reply = Uint8List(4 + (bytes?.length ?? 0));
    ByteData.sublistView(reply).setUint32(0, id);
    if (bytes != null) reply.setRange(4, reply.length, bytes);
    _bulk.add(
      frame((bytes == null ? _Kind.refusal : _Kind.chunk).index, reply),
    );
    unawaited(_pump());
  }
}
