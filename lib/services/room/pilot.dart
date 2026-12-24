import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'feed.dart';
import 'follower.dart';
import 'player.dart';
import 'session.dart';
import 'silence.dart';
import 'state.dart';
import 'wire.dart';

class RoomPilot {
  RoomPilot({
    required this.session,
    required this.player,
    required this.volumeOf,
    int trim = 0,
    Follower? follower,
  }) : follower =
           follower ??
           Follower(player: player, clock: session.clock, trim: trim) {
    this.follower
      ..onReport = _report
      ..onStuck = _reopen;
    session.onState = (_) => wake();
    player.onEnded = _ended;
    wake();
  }

  static const _nearEnd = 8 * 1000 * 1000;
  static const _mostReopened = 3;
  static const _early = 4;

  final RoomSession session;
  final RoomPlayer player;
  final double Function(RoomSong song) volumeOf;
  final Follower follower;
  final _feed = SongFeed();
  final drift = ValueNotifier<int?>(null);

  void Function(RoomSong song)? onUnplayable;
  void Function()? onDenied;

  late final Future<void> _warmed = _warm();
  String? _opened;
  String? _brought;
  String? _next;
  int _reopened = 0;
  bool _hushed = false;
  bool _dirty = false;
  bool _working = false;
  bool _closed = false;

  bool get hushed => _hushed;

  void hush(bool value) {
    if (_hushed == value) return;
    _hushed = value;
    wake();
  }

  void wake() => unawaited(_wake());

  void lineUp() {
    final next = session.queue.firstOrNull?.id;
    if (next == _next) return;
    _next = next;
    if (next != null && session.state.playing && !_hushed) _bringNext();
  }

  Future<void> _wake() async {
    _dirty = true;
    if (_working || _closed) return;
    _working = true;
    await _warmed;
    while (_dirty && !_closed) {
      _dirty = false;
      try {
        await _step(session.state);
      } on Object catch (error) {
        debugPrint('Room playback failed: $error');
      }
    }
    _working = false;
  }

  Future<void> _warm() async {
    try {
      final bytes = silence();
      await follower.warm(
        await _feed.add(
          'silence',
          'wav',
          bytes.length,
          (from, to) async => Uint8List.sublistView(bytes, from, to),
        ),
      );
    } on Object catch (error) {
      debugPrint('Room warm-up failed: $error');
    }
  }

  Future<void> _rest() async {
    follower.stop();
    session.listening = false;
    drift.value = null;
    await player.pause();
  }

  Future<void> _step(RoomState state) async {
    final song = state.song;
    if (song == null) {
      _opened = null;
      return _rest();
    }
    if (_hushed) {
      await _rest();
      if (state.waiting) session.ready(state.version);
      return;
    }
    while (!session.clock.ready && !_closed) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (_opened != song.id) {
      _opened = null;
      await _rest();
      await player.speed(1);
      if (_brought != song.id) {
        _brought = song.id;
        _reopened = 0;
      }
      try {
        await player.open(await _source(song));
        await player.volume(volumeOf(song));
      } on Object catch (error) {
        debugPrint('Room could not open a song: $error');
        if (_closed || session.state.song?.id != song.id) return;
        session.failed(state.version);
        if (++_reopened == 1) onUnplayable?.call(song);
        return;
      }
      if (_closed) return;
      _opened = song.id;
      follower.opened();
      session.listening = true;
    }
    if (state.waiting) return session.ready(state.version);
    if (state.playing) {
      if (!await player.claim()) return onDenied?.call();
      _bringNext();
    }
    unawaited(
      follower.apply(state).catchError((Object error) {
        debugPrint('Room playback failed: $error');
      }),
    );
  }

  void _reopen() {
    if (_closed || _hushed || ++_reopened > _mostReopened) return;
    _opened = null;
    wake();
  }

  void _ended() {
    final state = session.state;
    final song = state.song;
    if (_closed || song == null || _opened != song.id || !state.playing) {
      return;
    }
    final left = song.ms * 1000 - state.positionAt(session.clock.now);
    if (song.ms > 0 && left > _nearEnd && _reopened < 1) return _reopen();
    session.ended(state.version);
  }

  Future<Uri> _source(RoomSong song) async {
    final path = session.fileOf(song);
    if (path != null) return File(path).uri;
    return _feed.add(
      song.id,
      song.ext,
      song.size,
      (from, to) => _read(song, from, to),
    );
  }

  Future<Uint8List> _read(RoomSong song, int from, int to) async {
    while (true) {
      try {
        return await session.read(song, from, to);
      } on Object {
        if (_closed || session.songOf(song.id) == null) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    }
  }

  void _bringNext() {
    Timer(const Duration(seconds: 2), () {
      final next = session.queue.firstOrNull;
      if (_closed || next == null || session.fileOf(next) != null) return;
      final last = (next.size - 1) ~/ chunkBytes;
      for (final i in {
        for (var i = 0; i < _early; i++) math.min(i, last),
        last,
      }) {
        session
            .read(
              next,
              i * chunkBytes,
              math.min((i + 1) * chunkBytes, next.size),
            )
            .ignore();
      }
    });
  }

  void retune() {
    final song = session.state.song;
    if (song == null || _opened != song.id) return;
    player.volume(volumeOf(song)).ignore();
  }

  Future<void> retrim(int trim) => follower.retrim(trim, session.state);

  void _report(FollowReport report) {
    if (report.error != null) drift.value = report.error;
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    follower.stop();
    final parting = session.close();
    _feed.close();
    await player.dispose();
    drift.dispose();
    await parting;
  }
}
