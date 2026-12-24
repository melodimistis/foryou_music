import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../models/normalization.dart';
import '../models/song.dart';
import '../services/audio/audio_engine.dart';
import '../services/queue_store.dart';
import '../l10n/l10n.dart';
import 'player_stage.dart';

enum RepeatMode { off, all, one }

class PlayerController extends ChangeNotifier {
  PlayerController(
    this._engine, {
    required this.recordPlay,
    this.recordSkip,
    Random? random,
    this._store,
  }) : _random = random ?? Random() {
    _subs
      ..add(_engine.playingStream.listen(_onPlaying))
      ..add(_engine.positionStream.listen(_onPosition))
      ..add(_engine.durationStream.listen(_onDuration))
      ..add(_engine.completedStream.listen((_) => _onCompleted()))
      ..add(_engine.advancedStream.listen((_) => _onAdvanced()));
  }

  final AudioEngine _engine;
  final Future<void> Function(String songId) recordPlay;
  final Future<void> Function(String songId)? recordSkip;
  final Random _random;
  final QueueStore? _store;
  static const _saveEvery = Duration(seconds: 5);
  Duration _lastSaved = Duration.zero;
  final _subs = <StreamSubscription<dynamic>>[];

  List<Song> _original = const [];
  List<Song> _queue = const [];
  int _index = -1;
  bool _isPlaying = false;
  bool _shuffle = false;
  RepeatMode _repeat = RepeatMode.off;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _counted = false;
  int _loadToken = 0;
  Duration _crossfade = Duration.zero;
  NormalizationMode _normalization = NormalizationMode.off;
  Future<void> _nextSync = Future.value();
  String? _lastError;
  final _positions = StreamController<Duration>.broadcast(sync: true);
  PlayerStage? _stage;
  StreamSubscription<Duration>? _stageClock;
  int _stageRevision = 0;
  bool _live = false;

  bool get sharing => _stage != null;

  bool get onStage => _live;

  bool get remote => _live && _stage!.remote;

  bool get mayLead => !_live || _stage!.mayLead;

  bool get mayJump => !_live || _stage!.mayJump;

  bool mayRemove(Song song) => !_live || _stage!.mayRemove(song);

  void enter(PlayerStage stage) {
    leave();
    _stage = stage;
    _stageRevision = stage.revision;
    _stageClock = stage.positions.listen((p) {
      if (_live) _positions.add(p);
    });
    stage.addListener(_onStage);
    _onStage();
  }

  void leave() {
    final stage = _stage;
    if (stage == null) return;
    stage.removeListener(_onStage);
    unawaited(_stageClock?.cancel());
    _stageClock = null;
    _live = false;
    _stage = null;
    _revision++;
    notifyListeners();
    _positions.add(_position);
  }

  void _onStage() {
    final stage = _stage;
    if (stage == null) return;
    final live = stage.current != null;
    final changed = live != _live || stage.revision != _stageRevision;
    _live = live;
    _stageRevision = stage.revision;
    if (changed) _revision++;
    if (live && _isPlaying) _engine.pause().ignore();
    notifyListeners();
  }

  Song? get _own =>
      _index >= 0 && _index < _queue.length ? _queue[_index] : null;

  Song? get current => _live ? _stage!.current : _own;

  bool get hasSong => current != null;

  bool _ended = false;

  bool get ended => _live ? _stage!.ended : _ended;

  int _revision = 0;

  int get revision => _revision;

  void refreshSongs(Song? Function(String id) lookup) {
    var changed = false;
    List<Song> fresh(List<Song> songs) {
      List<Song>? out;
      for (var i = 0; i < songs.length; i++) {
        final old = songs[i];
        final now = lookup(old.id);
        if (now == null || identical(now, old)) continue;
        if (_looksDifferent(old, now)) changed = true;
        (out ??= List.of(songs))[i] = now;
      }
      return out ?? songs;
    }

    _queue = fresh(_queue);
    _original = fresh(_original);
    if (!changed) return;
    _revision++;
    notifyListeners();
  }

  static bool _looksDifferent(Song a, Song b) =>
      a.coverKey != b.coverKey ||
      a.title != b.title ||
      a.artist != b.artist ||
      a.album != b.album ||
      a.durationMs != b.durationMs ||
      a.available != b.available ||
      a.format != b.format ||
      a.sampleRate != b.sampleRate ||
      a.bitrate != b.bitrate ||
      a.bitDepth != b.bitDepth;
  List<Song> get queue => _live ? _stage!.queue : List.unmodifiable(_queue);
  bool get isPlaying => _live ? _stage!.isPlaying : _isPlaying;
  bool get shuffle => !_live && _shuffle;
  RepeatMode get repeat => _live ? RepeatMode.off : _repeat;
  Duration get duration => _live ? _stage!.duration : _duration;

  Duration get position => _live ? _stage!.position : _position;
  bool get hasNext =>
      _live ? _stage!.mayLead && _stage!.queue.length > 1 : _hasNext;
  bool get _hasNext =>
      _own != null && (_index < _queue.length - 1 || _repeat == RepeatMode.all);
  Song? get nextSong {
    if (!hasNext) return null;
    if (_live) return _stage!.queue[1];
    return _queue[_index < _queue.length - 1 ? _index + 1 : 0];
  }

  Song? get previousSong => !_live && _index > 0 ? _queue[_index - 1] : null;
  String? get lastError => _live ? null : _lastError;

  Stream<Duration> get positionStream => _positions.stream;

  Duration get crossfade => _crossfade;

  void setCrossfade(Duration value) {
    if (value == _crossfade) return;
    _crossfade = value;
    _syncNext();
  }

  NormalizationMode get normalization => _normalization;

  void setNormalization(NormalizationMode mode) {
    if (mode == _normalization) return;
    _normalization = mode;
    final song = _own;
    if (song == null) return;
    _engine
        .setGain(_normalization.factorFor(song))
        .catchError((Object e) => debugPrint('Could not set gain: $e'));
    _syncNext();
  }

  int? get _nextIndex {
    if (_own == null || _repeat == RepeatMode.one) return null;
    if (_index < _queue.length - 1) return _index + 1;
    if (_repeat == RepeatMode.all) return 0;
    return null;
  }

  Duration crossfadeBetween(Song from, Song to) {
    if (_crossfade <= Duration.zero) return Duration.zero;
    final album = from.album.trim();
    final sameAlbum =
        album.isNotEmpty &&
        album == to.album.trim() &&
        from.albumArtist == to.albumArtist;
    if (!sameAlbum) return _crossfade;
    final a = from.trackNumber;
    final b = to.trackNumber;
    final follows = a == null || b == null
        ? !_shuffle
        : b == a + 1 && from.discNumber == to.discNumber;
    return follows ? Duration.zero : _crossfade;
  }

  void _syncNext() {
    final playing = _own;
    final i = _nextIndex;
    final next = i == null ? null : _queue[i];
    final fade = playing == null || next == null
        ? Duration.zero
        : crossfadeBetween(playing, next);
    final gain = next == null ? 1.0 : _normalization.factorFor(next);
    _nextSync = _nextSync
        .then((_) => _engine.setNext(next?.uri, crossfade: fade, gain: gain))
        .catchError((Object e) => debugPrint('Could not queue next: $e'));
  }

  void _onAdvanced() {
    final i = _nextIndex;
    if (i == null) return;
    _index = i;
    final song = _own!;
    _counted = false;
    _ended = false;
    _position = Duration.zero;
    _lastSaved = Duration.zero;
    _duration = Duration(milliseconds: song.durationMs);
    _lastError = null;
    notifyListeners();
    _persist();
    _syncNext();
  }

  Future<void> playQueue(List<Song> songs, {int startIndex = 0}) async {
    if (startIndex < 0 || startIndex >= songs.length) return;
    final start = songs[startIndex];
    if (!start.available) return;
    final stage = _stage;
    if (stage != null) return stage.offer([start]);
    _original = songs.where((s) => s.available).toList();
    _queue = _shuffle ? _shuffledWithFirst(start) : List.of(_original);
    _index = _queue.indexOf(start);
    await _loadCurrent();
  }

  Future<void> togglePlay() => isPlaying ? pause() : play();

  Future<void> play() async {
    if (_live) return _stage!.play();
    if (!hasSong) return;
    _ended = false;
    if (_lastError != null) return _loadCurrent();
    await _engine.play();
  }

  Future<void> pause() async {
    if (_live) return _stage!.pause();
    await _engine.pause();
    _persist();
  }

  Future<void> next() async {
    if (_live) return hasNext ? _stage!.next() : null;
    final song = current;
    if (song != null && !_counted && hasNext) {
      recordSkip?.call(song.id).ignore();
    }
    await _advance();
  }

  Future<void> _advance() async {
    if (_queue.isEmpty) return;
    if (_index < _queue.length - 1) {
      _index++;
    } else if (_repeat == RepeatMode.all) {
      _index = 0;
    } else {
      return;
    }
    await _loadCurrent();
  }

  Future<void> previous() async {
    if (!hasSong) return;
    if (_live) return seek(Duration.zero);
    if (_position > const Duration(seconds: 3) || _index == 0) {
      await seek(Duration.zero);
      return;
    }
    await skipBack();
  }

  Future<void> skipBack() async {
    if (_live || _index <= 0) return;
    _index--;
    await _loadCurrent();
  }

  Future<void> playShuffled(List<Song> songs) async {
    final playable = [
      for (final (i, s) in songs.indexed)
        if (s.available) i,
    ];
    if (playable.isEmpty) return;
    final stage = _stage;
    if (stage != null) {
      return stage.offer([
        for (final i in playable..shuffle(_random)) songs[i],
      ]);
    }
    _shuffle = true;
    await playQueue(
      songs,
      startIndex: playable[_random.nextInt(playable.length)],
    );
  }

  Future<void> playCollection(
    List<Song> songs, {
    bool shuffle = false,
    RepeatMode repeat = RepeatMode.off,
    Iterable<int>? startAmong,
  }) async {
    final all = [
      for (final (i, s) in songs.indexed)
        if (s.available) i,
    ];
    final among = startAmong == null
        ? const <int>[]
        : [
            for (final i in startAmong)
              if (i >= 0 && i < songs.length && songs[i].available) i,
          ];
    final candidates = among.isNotEmpty ? among : all;
    if (candidates.isEmpty) return;
    final start = shuffle
        ? candidates[_random.nextInt(candidates.length)]
        : candidates.first;
    final stage = _stage;
    if (stage != null) {
      final rest = [
        for (final i in all)
          if (shuffle ? i != start : i > start) i,
      ];
      if (shuffle) rest.shuffle(_random);
      return stage.offer([
        for (final i in [start, ...rest]) songs[i],
      ]);
    }
    _shuffle = shuffle;
    _repeat = repeat;
    await playQueue(songs, startIndex: start);
  }

  Future<void> jumpTo(int index) async {
    if (_live) return mayJump ? _stage!.jumpTo(index) : null;
    if (index < 0 || index >= _queue.length) return;
    _index = index;
    await _loadCurrent();
  }

  Future<void> playNext(List<Song> songs) => _enqueue(songs, next: true);

  Future<void> addToQueue(List<Song> songs) => _enqueue(songs, next: false);

  Future<void> _enqueue(List<Song> songs, {required bool next}) async {
    final stage = _stage;
    if (stage != null) {
      return stage.offer([
        for (final s in {...songs})
          if (s.available) s,
      ]);
    }
    final playing = current;
    final added = <Song>[
      for (final s in {...songs})
        if (s.available && s != playing) s,
    ];
    if (playing == null) {
      if (added.isNotEmpty) await playQueue(added);
      return;
    }
    if (added.isEmpty) return;
    final moving = added.toSet();
    _queue = [
      for (final s in _queue)
        if (!moving.contains(s)) s,
    ];
    _original = [
      for (final s in _original)
        if (!moving.contains(s)) s,
    ];
    _index = _queue.indexOf(playing);
    if (next) {
      _queue.insertAll(_index + 1, added);
      final at = _original.indexOf(playing);
      _original.insertAll(at < 0 ? _original.length : at + 1, added);
    } else {
      _queue.addAll(added);
      _original.addAll(added);
    }
    notifyListeners();
    _persist();
    _syncNext();
  }

  void removeAt(int index) {
    if (_live) return _stage!.removeAt(index);
    if (index < 0 || index >= _queue.length || index == _index) return;
    final song = _queue.removeAt(index);
    _original = [
      for (final s in _original)
        if (s != song) s,
    ];
    if (index < _index) _index--;
    notifyListeners();
    _persist();
    _syncNext();
  }

  void moveItem(int from, int to) {
    if (_live) return;
    if (from < 0 || from >= _queue.length) return;
    final target = to.clamp(0, _queue.length - 1);
    if (from == target) return;
    final playing = current;
    final song = _queue.removeAt(from);
    _queue.insert(target, song);
    _index = playing == null ? _index : _queue.indexOf(playing);
    if (!_shuffle) _original = List.of(_queue);
    notifyListeners();
    _persist();
    _syncNext();
  }

  Future<void> seek(Duration position) async {
    if (_live) return mayLead ? _stage!.seek(position) : null;
    await _seekOwn(position);
  }

  Future<void> _seekOwn(Duration position) async {
    _position = position;
    await _engine.seek(position);
    notifyListeners();
    _persist();
  }

  void toggleShuffle() {
    if (_live) return;
    _shuffle = !_shuffle;
    final song = current;
    if (song != null) {
      _queue = _shuffle ? _shuffledWithFirst(song) : List.of(_original);
      _index = _queue.indexOf(song);
    }
    notifyListeners();
    _persist();
    _syncNext();
  }

  void cycleRepeat() {
    if (_live) return;
    _repeat = RepeatMode.values[(_repeat.index + 1) % RepeatMode.values.length];
    notifyListeners();
    _persist();
    _syncNext();
  }

  Future<bool> restore(Song? Function(String id) lookup) async {
    final saved = _store?.load();
    if (saved == null || _own != null) return false;
    List<Song> resolve(List<String> ids) => [
      for (final id in ids)
        if (lookup(id) case final s? when s.available) s,
    ];
    final queue = resolve(saved.queueIds);
    final currentId = saved.index >= 0 && saved.index < saved.queueIds.length
        ? saved.queueIds[saved.index]
        : null;
    final current = queue.where((s) => s.id == currentId).firstOrNull;
    if (current == null) return false;

    _queue = queue;
    _original = resolve(saved.originalIds);
    if (_original.isEmpty) _original = List.of(queue);
    _index = _queue.indexOf(current);
    _shuffle = saved.shuffle;
    _repeat = RepeatMode.values.firstWhere(
      (m) => m.name == saved.repeat,
      orElse: () => RepeatMode.off,
    );
    _duration = Duration(milliseconds: current.durationMs);
    _position = Duration(milliseconds: saved.positionMs);
    if (_duration > Duration.zero && _position > _duration) {
      _position = Duration.zero;
    }
    _lastSaved = _position;
    _counted = _position >= _countThreshold;
    _lastError = null;
    final token = ++_loadToken;
    notifyListeners();

    try {
      await _engine.load(current.uri, gain: _normalization.factorFor(current));
      if (token != _loadToken) return true;
      if (_position > Duration.zero) await _engine.seek(_position);
      _syncNext();
    } catch (_) {
      if (token != _loadToken) return true;
      _lastError = 'Could not open "${current.title}"';
      notifyListeners();
    }
    return true;
  }

  Duration get _countThreshold {
    const cap = Duration(seconds: 30);
    final half = _duration ~/ 2;
    return _duration > Duration.zero && half < cap ? half : cap;
  }

  void _persist() {
    final store = _store;
    final song = _own;
    if (store == null || song == null) return;
    _lastSaved = _position;
    store
        .save(
          SavedQueue(
            queueIds: [for (final s in _queue) s.id],
            originalIds: [for (final s in _original) s.id],
            index: _index,
            positionMs: _position.inMilliseconds,
            shuffle: _shuffle,
            repeat: _repeat.name,
          ),
        )
        .catchError((Object e) => debugPrint('Could not save queue: $e'));
  }

  List<Song> _shuffledWithFirst(Song first) {
    final rest = _original.where((s) => s != first).toList()..shuffle(_random);
    return [first, ...rest];
  }

  Future<void> _loadCurrent() async {
    final song = _own;
    if (song == null) return;
    final token = ++_loadToken;
    _counted = false;
    _ended = false;
    _position = Duration.zero;
    _duration = Duration(milliseconds: song.durationMs);
    _lastError = null;
    notifyListeners();

    _persist();
    try {
      await _engine.load(song.uri, gain: _normalization.factorFor(song));
      if (token != _loadToken) return;
      if (!_live) await _engine.play();
      _syncNext();
    } catch (_) {
      if (token != _loadToken) return;
      _lastError = Language.current.couldNotPlay(song.title);
      _isPlaying = false;
      notifyListeners();
    }
  }

  void _onPlaying(bool playing) {
    if (playing == _isPlaying) return;
    _isPlaying = playing;
    notifyListeners();
    if (!playing) _persist();
  }

  void _onDuration(Duration? d) {
    if (d == null || d == Duration.zero || d == _duration) return;
    _duration = d;
    notifyListeners();
  }

  void _onPosition(Duration p) {
    _position = p;
    if (!_live) _positions.add(p);
    final song = _own;
    if (song != null && (p - _lastSaved).abs() >= _saveEvery) _persist();
    if (_counted || song == null) return;

    if (p >= _countThreshold) {
      _counted = true;
      recordPlay(song.id).ignore();
    }
  }

  Future<void> _onCompleted() async {
    if (_own == null) return;
    if (_repeat == RepeatMode.one) {
      _counted = false;
      await _seekOwn(Duration.zero);
      if (!_live) await _engine.play();
      return;
    }

    final atEnd = _index >= _queue.length - 1;
    if (atEnd && _repeat == RepeatMode.off) {
      _ended = true;
      notifyListeners();
      await _engine.pause();
      await _seekOwn(Duration.zero);
      return;
    }
    await _advance();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _stage?.removeListener(_onStage);
    _stageClock?.cancel();
    _positions.close();
    _engine.dispose();
    super.dispose();
  }
}
