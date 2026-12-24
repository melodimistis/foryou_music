import 'package:audio_service/audio_service.dart';

import 'media_controls.dart';
import '../../l10n/l10n.dart';
import '../../app/format.dart';

class AudioServiceAdapter implements MediaControlsAdapter {
  _Handler? _handler;

  @override
  Future<void> start(MediaCommands commands) async {
    _handler = await AudioService.init(
      builder: () => _Handler(commands),
      config: AudioServiceConfig(
        androidNotificationChannelId: 'com.melodimistis.foryou.playback',
        androidNotificationChannelName: Language.current.playbackChannel,
        androidNotificationChannelDescription:
            Language.current.playbackChannelBody,
        androidNotificationIcon: 'drawable/ic_stat_foryou',
        androidStopForegroundOnPause: true,
      ),
    );
  }

  @override
  void update(MediaSnapshot s) => _handler?.show(s);

  @override
  Future<void> dispose() async {
    await _handler?.stop();
  }
}

class _Handler extends BaseAudioHandler {
  _Handler(this._commands);

  final MediaCommands _commands;
  MediaItem? _item;

  void show(MediaSnapshot s) {
    if (!s.hasSong) {
      _item = null;
      playbackState.add(
        PlaybackState(processingState: AudioProcessingState.idle),
      );
      return;
    }

    final item = MediaItem(
      id: s.id!,
      title: s.title,
      artist: artistOrUnknown(s.artist),
      album: s.album.isEmpty ? null : s.album,
      duration: s.duration > Duration.zero ? s.duration : null,
      artUri: s.artPath == null ? null : Uri.file(s.artPath!),
    );
    if (item.id != _item?.id ||
        item.duration != _item?.duration ||
        item.title != _item?.title ||
        item.artUri != _item?.artUri) {
      _item = item;
      mediaItem.add(item);
    }

    playbackState.add(
      PlaybackState(
        controls: [
          if (s.canSeek) MediaControl.skipToPrevious,
          s.playing ? MediaControl.pause : MediaControl.play,
          if (s.canSeek) MediaControl.skipToNext,
        ],
        androidCompactActionIndices: s.canSeek ? const [0, 1, 2] : const [0],
        systemActions: s.canSeek ? const {MediaAction.seek} : const {},
        processingState: AudioProcessingState.ready,
        playing: s.playing,
        updatePosition: s.position,
        updateTime: s.capturedAt,
      ),
    );
  }

  @override
  Future<void> play() => _commands.play();

  @override
  Future<void> pause() => _commands.pause();

  @override
  Future<void> skipToNext() => _commands.next();

  @override
  Future<void> skipToPrevious() => _commands.previous();

  @override
  Future<void> seek(Duration position) => _commands.seek(position);

  @override
  Future<void> stop() async {
    await _commands.pause();
    _item = null;
    playbackState.add(
      PlaybackState(processingState: AudioProcessingState.idle),
    );
    await super.stop();
  }
}
