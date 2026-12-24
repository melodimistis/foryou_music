import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../app/format.dart';
import '../../l10n/l10n.dart';
import '../../models/lyrics.dart';
import '../../models/song.dart';
import '../../providers/collections_controller.dart';
import '../../providers/player_controller.dart';
import '../../providers/yoru_controller.dart';
import '../covers/cover_store.dart';
import '../greetings.dart';

class HomeWidgetBridge {
  HomeWidgetBridge({
    required this.player,
    required this.collections,
    required this.yoru,
    required this.lyrics,
    this.language,
    MethodChannel? channel,
    this.coverPath = _storedCover,
    this.progressEvery = const Duration(seconds: 10),
  }) : channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'foryou/home_widget';

  static bool get supported => !kIsWeb && Platform.isAndroid;

  final PlayerController player;
  final CollectionsController collections;
  final YoruController yoru;
  final Future<Lyrics?> Function(Song song) lyrics;
  final Listenable? language;
  final MethodChannel channel;
  final String? Function(String coverKey) coverPath;
  final Duration progressEvery;

  StreamSubscription<Duration>? _positions;
  String? _songId;
  Lyrics? _lyrics;
  String _line = '';
  String? _idle;
  Duration _progress = Duration.zero;
  bool _wasPlaying = false;
  Map<String, Object?>? _sent;

  static String? _storedCover(String coverKey) =>
      CoverStore.fileFor(coverKey)?.path;

  Future<void> start({Future<void>? ready}) async {
    channel.setMethodCallHandler(_onCall);
    player.addListener(_changed);
    collections.addListener(_changed);
    yoru.addListener(_changed);
    language?.addListener(_changed);
    _positions = player.positionStream.listen(_tick);
    _changed();
    if (ready != null) await ready;
    try {
      final action = await channel.invokeMethod<String>('takeLaunchAction');
      if (action != null) await handle(action);
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  void dispose() {
    player.removeListener(_changed);
    collections.removeListener(_changed);
    yoru.removeListener(_changed);
    language?.removeListener(_changed);
    unawaited(_positions?.cancel());
    channel.setMethodCallHandler(null);
  }

  Future<Object?> _onCall(MethodCall call) async {
    if (call.method == 'action' && call.arguments is String) {
      await handle(call.arguments as String);
    }
    return null;
  }

  Future<void> handle(String action) async {
    final song = player.current;
    switch (action) {
      case 'toggle':
        if (song != null) await player.togglePlay();
      case 'play':
        if (song != null && !player.isPlaying) await player.play();
      case 'previous':
        if (song != null) await player.previous();
      case 'next':
        if (song != null && player.hasNext) await player.next();
      case 'favourite':
        if (song != null && !song.borrowed) {
          await collections.toggleFavourite(song.id);
        }
    }
  }

  void _changed() {
    final song = player.current;
    if (song?.id != _songId) {
      _songId = song?.id;
      _lyrics = null;
      _line = '';
      _progress = player.position;
      if (song != null) unawaited(_loadLyrics(song));
    }
    if (player.isPlaying != _wasPlaying) {
      _wasPlaying = player.isPlaying;
      _progress = player.position;
    }
    unawaited(_push());
  }

  Future<void> _loadLyrics(Song song) async {
    final loaded = await lyrics(song);
    if (player.current?.id != song.id) return;
    _lyrics = loaded != null && loaded.synced ? loaded : null;
    _line = _lineAt(player.position);
    await _push();
  }

  String _lineAt(Duration position) {
    final found = _lyrics;
    if (found == null) return '';
    final i = found.indexAt(position);
    return i < 0 ? '' : found.lines[i].text.trim();
  }

  void _tick(Duration position) {
    final line = _lineAt(position);
    final jumped = (position - _progress).abs() >= progressEvery;
    if (line == _line && !jumped) return;
    _line = line;
    if (jumped) _progress = position;
    unawaited(_push());
  }

  Map<String, Object?> snapshot() {
    final l = Language.current;
    final song = player.current;
    if (song == null) {
      _idle ??= yoru.enabled ? Greetings.random(words: l) : '';
      return {
        'hasSong': false,
        'title': 'ForYou Music',
        'artist': l.nothingPlaying,
        'lyric': _idle,
        'cover': '',
        'playing': false,
        'hasNext': false,
        'favourite': false,
        'position': 0,
        'duration': 0,
        ..._labels(l),
      };
    }
    _idle = null;
    return {
      'hasSong': true,
      'title': song.title,
      'artist': artistOrUnknown(song.artist, l),
      'lyric': _line,
      'cover': coverPath(song.coverKey) ?? '',
      'playing': player.isPlaying,
      'hasNext': player.hasNext,
      'favourite': collections.isFavourite(song.id),
      'position': _progress.inMilliseconds,
      'duration': player.duration.inMilliseconds,
      ..._labels(l),
    };
  }

  static Map<String, Object?> _labels(AppLocalizations l) => {
    'playLabel': l.play,
    'pauseLabel': l.pause,
    'previousLabel': l.previous,
    'nextLabel': l.next,
    'favouriteLabel': l.favourite,
    'unfavouriteLabel': l.unfavourite,
  };

  Future<void> _push() async {
    final data = snapshot();
    if (mapEquals(data, _sent)) return;
    _sent = data;
    try {
      await channel.invokeMethod<void>('update', data);
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}
