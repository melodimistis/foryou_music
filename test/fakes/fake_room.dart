import 'package:foryou_music/services/room/clock.dart';
import 'package:foryou_music/services/room/finder.dart';
import 'package:foryou_music/services/room/keeper.dart';
import 'package:foryou_music/services/room/player.dart';

class FakeBeacon implements Beacon {
  FakeBeacon(this.card);

  final RoomCard Function() card;
  bool closed = false;

  @override
  void close() => closed = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class FakeFinder implements Finder {
  FakeFinder(this._radio, this.onChange);

  final FakeRadio _radio;

  @override
  final void Function() onChange;

  bool closed = false;

  @override
  List<FoundRoom> get rooms => _radio.rooms;

  @override
  void close() => closed = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class FakeRadio extends RoomRadio {
  FakeRadio({this.own = const ['192.168.1.5']});

  List<String> own;
  List<FoundRoom> rooms = const [];
  final beacons = <FakeBeacon>[];
  final finders = <FakeFinder>[];

  void show(List<FoundRoom> found) {
    rooms = found;
    for (final finder in finders) {
      if (!finder.closed) finder.onChange();
    }
  }

  @override
  Future<Beacon> speak(RoomCard Function() card) async {
    final beacon = FakeBeacon(card);
    beacons.add(beacon);
    return beacon;
  }

  @override
  Future<Finder> listen(void Function() onChange) async {
    final finder = FakeFinder(this, onChange);
    finders.add(finder);
    return finder;
  }

  @override
  Future<List<String>> addresses() async => own;
}

class FakeKeeper implements RoomKeeper {
  FakeKeeper(this.name, {this.active = false});

  final String name;

  @override
  final bool active;

  @override
  void Function()? onLeave;

  @override
  void Function()? onShow;

  @override
  void Function(int knock, bool yes)? onAnswer;

  final calls = <String>[];

  @override
  Future<String> deviceName() async => name;

  @override
  Future<void> listen(bool on) async => calls.add('listen $on');

  @override
  Future<void> stay(String title, String text, {bool open = false}) async =>
      calls.add('stay $title, $text${open ? ', open' : ''}');

  @override
  Future<void> rest() async => calls.add('rest');

  @override
  Future<void> knock(int id, String title, String text) async =>
      calls.add('knock $title');

  @override
  Future<void> answered(int id) async => calls.add('answered');
}

class FakeVoice implements RoomPlayer {
  @override
  void Function()? onEnded;

  @override
  void Function(int? id)? onSession;

  final opened = <Uri>[];
  final volumes = <double>[];
  bool playing = false;
  bool disposed = false;
  bool allowed = true;
  int _base = 0;
  int _since = 0;

  bool get inSong => playing && opened.length > 1;

  int get _heard => playing ? _base + Local.now - _since : _base;

  @override
  Future<bool> claim() async => allowed;

  @override
  Future<void> open(Uri source) async {
    opened.add(source);
    _base = 0;
  }

  @override
  Future<void> play() async {
    if (playing) return;
    _since = Local.now;
    playing = true;
  }

  @override
  Future<void> pause() async {
    _base = _heard;
    playing = false;
  }

  @override
  Future<void> seek(int position) async {
    _base = position;
    _since = Local.now;
  }

  @override
  Future<void> speed(double value) async {}

  @override
  Future<void> volume(double value) async => volumes.add(value);

  @override
  Future<Reading?> read() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return playing ? Reading(_heard, Local.now) : null;
  }

  @override
  Future<void> dispose() async => disposed = true;
}
