import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'clock.dart';
import 'session.dart';
import 'state.dart';

const _port = 47811;
const _pace = Duration(milliseconds: 1500);
const _longest = 1400;

final _inner = RegExp(
  r'^(lxc|docker|podman|virbr|vmnet|vboxnet|veth|br-|tun|tap|wg|tailscale|'
  r'rmnet|ccmni|pdp|dummy)',
);

bool isNearby(InternetAddress address) {
  final raw = address.rawAddress;
  if (address.isLoopback || address.isLinkLocal) return true;
  if (address.type != InternetAddressType.IPv4) return false;
  return raw[0] == 10 ||
      (raw[0] == 172 && raw[1] >= 16 && raw[1] < 32) ||
      (raw[0] == 192 && raw[1] == 168);
}

Future<List<InternetAddress>> ownAddresses() async {
  final found = await NetworkInterface.list(type: InternetAddressType.IPv4);
  return [
    for (final interface in found)
      if (!_inner.hasMatch(interface.name))
        for (final address in interface.addresses)
          if (!address.isLoopback && isNearby(address)) address,
  ];
}

typedef RoomAddress = ({String host, int port});

RoomAddress? readAddress(String text) {
  final parts = text.trim().split(':');
  if (parts.length > 2) return null;
  final host = InternetAddress.tryParse(parts.first.trim());
  final port = parts.length == 1 ? roomPort : int.tryParse(parts.last.trim());
  if (host == null || host.type != InternetAddressType.IPv4) return null;
  if (!isNearby(host) || port == null || port < 1 || port > 65535) return null;
  return (host: host.address, port: port);
}

String writeAddress(String host, int port) =>
    port == roomPort ? host : '$host:$port';

Future<List<InternetAddress>> _everyone() async => [
  InternetAddress('255.255.255.255'),
  for (final address in await ownAddresses())
    InternetAddress(
      '${address.address.substring(0, address.address.lastIndexOf('.'))}.255',
    ),
];

Map<String, Object?>? _read(Datagram data) {
  if (data.data.length > _longest) return null;
  try {
    final json = jsonDecode(utf8.decode(data.data));
    return json is Map<String, Object?> && json['app'] == roomApp ? json : null;
  } on FormatException {
    return null;
  }
}

void _shout(RawDatagramSocket socket, List<int> bytes) {
  _everyone().then((all) {
    for (final address in all) {
      try {
        socket.send(bytes, address, _port);
      } on Object {
        continue;
      }
    }
  }).ignore();
}

Future<RawDatagramSocket> _shared() => RawDatagramSocket.bind(
  InternetAddress.anyIPv4,
  _port,
  reuseAddress: true,
  reusePort: !Platform.isWindows,
);

@immutable
class RoomCard {
  const RoomCard({
    required this.id,
    required this.name,
    required this.port,
    this.people = 1,
    this.who = '',
    this.title = '',
    this.artist = '',
    this.art = '',
  });

  final String id;
  final String name;
  final int port;
  final int people;
  final String who;
  final String title;
  final String artist;
  final String art;

  static RoomCard? read(Map<String, Object?> json) {
    final id = json['id'];
    final port = json['port'];
    final name = json['name'];
    final people = json['people'];
    if (id is! String || id.isEmpty || id.length > 32) return null;
    if (name is! String || port is! int || port < 1 || port > 65535) {
      return null;
    }
    String text(String key, int longest) {
      final value = json[key];
      return value is String ? cleanText(value, longest) : '';
    }

    final art = text('art', 64);
    return RoomCard(
      id: id,
      name: cleanName(name),
      port: port,
      people: people is int ? people.clamp(1, RoomHost.mostPeople) : 1,
      who: text('who', 24),
      title: text('title', 60),
      artist: text('artist', 60),
      art: RoomSong.isArt(art) ? art : '',
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'port': port,
    'people': people,
    'who': who,
    if (title.isNotEmpty) 'title': cleanText(title, 60),
    if (artist.isNotEmpty) 'artist': cleanText(artist, 60),
    if (art.isNotEmpty) 'art': art,
  };

  List<int> hello() {
    List<int> pack(Map<String, Object?> card) =>
        utf8.encode(jsonEncode({'app': roomApp, 'say': 'room', ...card}));
    final full = pack(toJson());
    if (full.length <= _longest) return full;
    return pack(RoomCard(id: id, name: name, port: port).toJson());
  }

  @override
  bool operator ==(Object other) =>
      other is RoomCard &&
      other.id == id &&
      other.name == name &&
      other.port == port &&
      other.people == people &&
      other.who == who &&
      other.title == title &&
      other.artist == artist &&
      other.art == art;

  @override
  int get hashCode => Object.hash(id, name, port, people, title, art);
}

class RoomRadio {
  const RoomRadio();

  Future<Beacon> speak(RoomCard Function() card) => Beacon.open(card);

  Future<Finder> listen(void Function() onChange) => Finder.open(onChange);

  Future<List<String>> addresses() async => [
    for (final address in await ownAddresses()) address.address,
  ];
}

class Beacon {
  Beacon._(this._socket, this._card) {
    _socket
      ..broadcastEnabled = true
      ..listen((event) {
        if (event != RawSocketEvent.read) return;
        final data = _socket.receive();
        if (data == null || !isNearby(data.address)) return;
        if (_read(data)?['say'] == 'who') _answer(data);
      }, onError: (_) {});
    _timer = Timer.periodic(_pace, (_) {
      _answers = 0;
      _shout(_socket, _card().hello());
    });
    _shout(_socket, _card().hello());
  }

  static Future<Beacon> open(RoomCard Function() card) async =>
      Beacon._(await _shared(), card);

  static const _mostAnswers = 24;

  final RawDatagramSocket _socket;
  final RoomCard Function() _card;
  late final Timer _timer;
  int _answers = 0;

  void _answer(Datagram data) {
    if (++_answers > _mostAnswers) return;
    try {
      _socket.send(_card().hello(), data.address, data.port);
    } on Object {
      return;
    }
  }

  void close() {
    _timer.cancel();
    _socket.close();
  }
}

class FoundRoom {
  const FoundRoom(this.card, this.host, this.seen);

  final RoomCard card;
  final String host;
  final int seen;
}

class Finder {
  Finder._(this._sockets, this.onChange) {
    for (final socket in _sockets) {
      socket
        ..broadcastEnabled = true
        ..listen((event) {
          if (event != RawSocketEvent.read) return;
          final data = socket.receive();
          if (data != null) hear(data);
        }, onError: (_) {});
    }
    _timer = Timer.periodic(_pace, (_) => _ask());
    _ask();
  }

  static Future<Finder> open(void Function() onChange) async {
    final sockets = [await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0)];
    try {
      sockets.add(await _shared());
    } on SocketException {
      return Finder._(sockets, onChange);
    }
    return Finder._(sockets, onChange);
  }

  static const _forget = 7 * 1000 * 1000;
  static const _most = 20;

  final List<RawDatagramSocket> _sockets;
  final void Function() onChange;
  final _rooms = <String, FoundRoom>{};
  late final Timer _timer;

  List<FoundRoom> get rooms => _rooms.values.toList()
    ..sort((a, b) {
      final byName = a.card.name.compareTo(b.card.name);
      return byName != 0 ? byName : a.card.id.compareTo(b.card.id);
    });

  void _ask() {
    final before = _rooms.length;
    _rooms.removeWhere((_, room) => Local.now - room.seen > _forget);
    if (_rooms.length != before) onChange();
    _shout(
      _sockets.first,
      utf8.encode(jsonEncode({'app': roomApp, 'say': 'who'})),
    );
  }

  @visibleForTesting
  void hear(Datagram data) {
    if (!isNearby(data.address)) return;
    final json = _read(data);
    if (json == null || json['say'] != 'room') return;
    final card = RoomCard.read(json);
    if (card == null) return;
    final old = _rooms[card.id];
    if (old == null && _rooms.length >= _most) return;
    final host = data.address.address;
    if (old != null &&
        old.host != host &&
        Local.now - old.seen < _forget ~/ 2) {
      return;
    }
    _rooms[card.id] = FoundRoom(card, host, Local.now);
    if (old == null || old.card != card || old.host != host) onChange();
  }

  void close() {
    _timer.cancel();
    for (final socket in _sockets) {
      socket.close();
    }
  }
}
