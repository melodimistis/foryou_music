import 'dart:async';
import 'dart:math' as math;

import 'package:media_kit/media_kit.dart';

import 'clock.dart';
import 'player.dart';

class DesktopPlayer implements RoomPlayer {
  DesktopPlayer() {
    _ended = _player.stream.completed.listen((done) {
      if (done) onEnded?.call();
    });
  }

  static const _patience = Duration(seconds: 12);

  final _player = Player(
    configuration: const PlayerConfiguration(
      title: 'ForYou Music',
      protocolWhitelist: ['file', 'http', 'tcp'],
    ),
  );
  late final StreamSubscription<bool> _ended;
  bool _ready = false;

  @override
  void Function()? onEnded;

  @override
  void Function(int? id)? onSession;

  NativePlayer get _native => _player.platform! as NativePlayer;

  Future<String> _get(String name) =>
      _native.getProperty(name, waitForInitialization: false);

  Future<void> _until(Future<bool> Function() done) async {
    final give = Stopwatch()..start();
    while (!await done()) {
      if (give.elapsed > _patience) throw TimeoutException('mpv', _patience);
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  @override
  Future<bool> claim() async => true;

  @override
  Future<void> open(Uri source) async {
    if (!_ready) {
      _ready = true;
      await _native.setProperty('cache-on-disk', 'no');
    }
    await _player.open(Media('$source'), play: false);
    await _until(
      () async =>
          (await _get('duration')).isNotEmpty &&
          (await _get('audio-params/samplerate')).isNotEmpty,
    );
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(int position) async {
    await _player.seek(Duration(microseconds: position));
    await _until(
      () async =>
          await _get('seeking') == 'no' &&
          await _get('paused-for-cache') != 'yes',
    );
  }

  @override
  Future<void> speed(double value) => _player.setRate(value);

  @override
  Future<void> volume(double value) =>
      _player.setVolume(math.pow(value.clamp(0, 1), 1 / 3) * 100);

  @override
  Future<Reading?> read() async {
    Reading? best;
    var shortest = 1 << 40;
    for (var i = 0; i < 5; i++) {
      if (i > 0) await Future<void>.delayed(const Duration(milliseconds: 17));
      final before = Local.now;
      final text = await _get('audio-pts');
      final after = Local.now;
      final seconds = double.tryParse(text);
      if (seconds == null) return null;
      if (after - before < shortest) {
        shortest = after - before;
        best = Reading((seconds * 1e6).round(), (before + after) ~/ 2);
      }
    }
    return best;
  }

  @override
  Future<void> dispose() async {
    await _ended.cancel();
    await _player.dispose();
  }
}
