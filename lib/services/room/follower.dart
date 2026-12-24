import 'dart:async';
import 'dart:math' as math;

import 'clock.dart';
import 'player.dart';
import 'state.dart';

enum FollowStep { start, check, nudge, jump }

class FollowReport {
  const FollowReport(this.step, this.error, this.lead);

  final FollowStep step;
  final int? error;
  final int lead;
}

class Follower {
  Follower({
    required this.player,
    required this.clock,
    this.lead = 80 * 1000,
    this._trim = 0,
    Future<void> Function(int local)? sleepUntil,
    int Function()? local,
  }) : _local = local ?? (() => Local.now),
       _sleepUntil = sleepUntil ?? _sleepExactly;

  static const settle = Duration(milliseconds: 900);
  static const again = Duration(milliseconds: 700);
  static const steady = Duration(seconds: 5);
  static const missing = Duration(milliseconds: 400);
  static const close = 5 * 1000;
  static const far = 120 * 1000;
  static const fastest = 0.03;
  static const shortest = 1200 * 1000;
  static const longestLead = 600 * 1000;
  static const lost = 5 * 1000 * 1000;
  static const stuckAfter = 15 * 1000 * 1000;

  final RoomPlayer player;
  final RoomClock clock;
  final Future<void> Function(int local) _sleepUntil;
  final int Function() _local;

  void Function(FollowReport report)? onReport;
  void Function()? onStuck;

  int lead;
  int _trim;
  int _run = 0;
  int _joinMargin = 700 * 1000;
  int _seekCost = 120 * 1000;
  bool _fast = false;

  int? _parked;

  int get trim => _trim;

  static Future<void> _sleepExactly(int local) async {
    const spin = 3000;
    final wait = local - Local.now - spin;
    if (wait > 0) await Future<void>.delayed(Duration(microseconds: wait));
    while (Local.now < local) {}
  }

  void stop() => _run++;

  Future<void> warm(Uri silence) async {
    await player.open(silence);
    int? delay;
    for (final wait in const [300, 900]) {
      await player.seek(0);
      final started = _local();
      await player.play();
      await Future<void>.delayed(Duration(milliseconds: wait));
      final reading = await player.read();
      await player.pause();
      if (reading != null) delay = reading.at - started - reading.position;
    }
    if (delay != null && delay < longestLead) lead = math.max(0, delay);
    _parked = null;
  }

  void opened() {
    _run++;
    _parked = 0;
  }

  Future<void> retrim(int trim, RoomState state) async {
    _trim = trim;
    if (state.playing) await apply(state, keep: true);
  }

  Future<void> apply(RoomState state, {bool keep = false}) async {
    final run = ++_run;
    await _calm();
    if (run != _run) return;
    if (!state.playing) {
      await player.pause();
      if (run == _run) await _park(state.position);
      return;
    }
    if (!keep) await _begin(run, state);
    await _hold(run, state, first: !keep);
  }

  Future<void> _calm() async {
    if (!_fast) return;
    _fast = false;
    await player.speed(1);
  }

  Future<void> _park(int position) async {
    if (_parked == position) return;
    _parked = null;
    await player.seek(position);
    _parked = position;
  }

  Future<void> _begin(int run, RoomState state) async {
    var ready = _parked == state.position;
    while (run == _run) {
      final int meet;
      if (ready && clock.now + lead < state.at) {
        meet = state.at;
      } else {
        await player.pause();
        if (run != _run) return;
        meet = math.max(state.at, clock.now + lead + _joinMargin);
        await _park(math.max(0, state.positionAt(meet) + _trim));
        ready = false;
      }
      if (run != _run) return;
      final early = meet - lead - clock.now;
      if (early < 0) {
        _joinMargin = math.min(_joinMargin * 2, 6 * 1000 * 1000);
        continue;
      }
      final from = ready ? _trim : 0;
      await _sleepUntil(meet - lead - from - clock.offset);
      if (run != _run) return;
      _parked = null;
      await player.play();
      onReport?.call(FollowReport(FollowStep.start, null, lead));
      return;
    }
  }

  Future<int?> _error(RoomState state) async {
    final reading = await player.read();
    if (reading == null) return null;
    final expected = state.positionAt(clock.toRoom(reading.at)) + _trim;
    return reading.position - expected;
  }

  Future<void> _hold(int run, RoomState state, {required bool first}) async {
    var fresh = first;
    var sought = false;
    var heard = _local();
    if (first) await Future<void>.delayed(settle);
    while (run == _run) {
      final error = await _error(state);
      if (run != _run) return;
      if (error == null) {
        if (_local() - heard > stuckAfter) {
          _run++;
          onStuck?.call();
          return;
        }
        await Future<void>.delayed(missing);
        continue;
      }
      heard = _local();
      if (fresh && error.abs() < longestLead) {
        lead = (lead - error ~/ 2).clamp(0, longestLead);
      }
      if (sought) {
        _seekCost = (_seekCost - error).clamp(0, 2 * 1000 * 1000);
      }
      fresh = false;
      sought = false;
      if (error.abs() > lost) {
        onReport?.call(FollowReport(FollowStep.jump, error, lead));
        await _begin(run, state);
        if (run == _run) await Future<void>.delayed(settle);
        continue;
      }
      if (error.abs() > far) {
        onReport?.call(FollowReport(FollowStep.jump, error, lead));
        sought = error < 0;
        await (sought ? _catchUp(state) : _holdBack(run, error));
        if (run == _run) await Future<void>.delayed(settle);
        continue;
      }
      if (error.abs() <= close) {
        onReport?.call(FollowReport(FollowStep.check, error, lead));
        await Future<void>.delayed(steady);
        continue;
      }
      onReport?.call(FollowReport(FollowStep.nudge, error, lead));
      await _nudge(run, error);
      if (run == _run) await Future<void>.delayed(again);
    }
  }

  Future<void> _catchUp(RoomState state) =>
      player.seek(state.positionAt(clock.now + _seekCost) + _trim);

  Future<void> _holdBack(int run, int error) async {
    await player.pause();
    await _sleepUntil(_local() + error);
    if (run == _run) await player.play();
  }

  Future<void> _nudge(int run, int error) async {
    final amount = math.min(error.abs() / shortest, fastest);
    final time = (error.abs() / amount).round();
    _fast = true;
    final started = _local();
    await player.speed(error > 0 ? 1 - amount : 1 + amount);
    await _sleepUntil(started + time);
    if (run != _run) return;
    await _calm();
  }
}
