import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

import 'clock.dart';
import 'player.dart';
import 'wire.dart';

class AndroidPlayer implements RoomPlayer {
  static const _tiny = 0.00005;
  static const _probes = 5;

  final _events = StreamController<PlaybackEventMessage>.broadcast();
  Future<AudioPlayerPlatform>? _opening;
  final _id = token();
  double _speed = 1;
  bool _nudge = false;
  bool _playing = false;
  int? _session;

  @override
  void Function()? onEnded;

  @override
  void Function(int? id)? onSession;

  Future<AudioPlayerPlatform> get _raw => _opening ??= _start();

  Future<AudioPlayerPlatform> _start() async {
    final raw = await JustAudioPlatform.instance.init(
      InitRequest(
        id: _id,
        androidOffloadSchedulingEnabled: false,
        audioLoadConfiguration: AudioLoadConfigurationMessage(
          darwinLoadControl: null,
          androidLivePlaybackSpeedControl: null,
          androidLoadControl: AndroidLoadControlMessage(
            minBufferDuration: const Duration(seconds: 50),
            maxBufferDuration: const Duration(seconds: 50),
            bufferForPlaybackDuration: const Duration(milliseconds: 1000),
            bufferForPlaybackAfterRebufferDuration: const Duration(seconds: 2),
            targetBufferBytes: null,
            prioritizeTimeOverSizeThresholds: false,
            backBufferDuration: Duration.zero,
          ),
        ),
      ),
    );
    var ended = false;
    raw.playbackEventMessageStream.listen((event) {
      final done = event.processingState == ProcessingStateMessage.completed;
      if (done && !ended) onEnded?.call();
      ended = done;
      final session = event.androidAudioSessionId;
      if (session != null && session != _session) {
        _session = session;
        onSession?.call(session);
      }
      if (!_events.isClosed) _events.add(event);
    }, onError: (_) {});
    await raw.setAndroidAudioAttributes(
      SetAndroidAudioAttributesRequest(contentType: 2, flags: 0, usage: 1),
    );
    return raw;
  }

  @override
  Future<bool> claim() async =>
      (await AudioSession.instance).setActive(true).catchError((_) => true);

  @override
  Future<void> open(Uri source) async {
    final raw = await _raw;
    await pause();
    await raw.load(
      LoadRequest(
        audioSourceMessage: ConcatenatingAudioSourceMessage(
          id: '',
          children: [
            ProgressiveAudioSourceMessage(id: token(), uri: '$source'),
          ],
          useLazyPreparation: true,
          shuffleOrder: const [0],
        ),
        initialPosition: Duration.zero,
        initialIndex: 0,
      ),
    );
  }

  @override
  Future<void> play() async {
    final raw = await _raw;
    _playing = true;
    raw.play(PlayRequest()).ignore();
  }

  @override
  Future<void> pause() async {
    _playing = false;
    await (await _raw).pause(PauseRequest());
  }

  @override
  Future<void> seek(int position) async {
    await (await _raw).seek(
      SeekRequest(position: Duration(microseconds: position), index: 0),
    );
  }

  @override
  Future<void> speed(double value) async {
    _speed = value;
    await (await _raw).setSpeed(SetSpeedRequest(speed: value));
  }

  @override
  Future<void> volume(double value) async {
    await (await _raw).setVolume(SetVolumeRequest(volume: value));
  }

  @override
  Future<Reading?> read() async {
    final raw = await _raw;
    Reading? best;
    for (var i = 0; i < _probes; i++) {
      if (!_playing) return null;
      if (i > 0) await Future<void>.delayed(const Duration(milliseconds: 37));
      _nudge = !_nudge;
      final fresh = _events.stream.first.timeout(
        const Duration(milliseconds: 400),
      );
      fresh.ignore();
      await raw.setSpeed(
        SetSpeedRequest(speed: _nudge ? _speed + _tiny : _speed),
      );
      final PlaybackEventMessage event;
      try {
        event = await fresh;
      } on Object {
        return null;
      }
      if (event.processingState != ProcessingStateMessage.ready) return null;
      final age = DateTime.now().difference(event.updateTime).inMicroseconds;
      final reading = Reading(
        event.updatePosition.inMicroseconds,
        Local.now - age,
      );
      if (best == null ||
          reading.position - reading.at > best.position - best.at) {
        best = reading;
      }
    }
    return best;
  }

  @override
  Future<void> dispose() async {
    final opening = _opening;
    if (opening == null) return;
    await opening;
    onSession?.call(null);
    await JustAudioPlatform.instance.disposePlayer(
      DisposePlayerRequest(id: _id),
    );
    await _events.close();
  }
}
