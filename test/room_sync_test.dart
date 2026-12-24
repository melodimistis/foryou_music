import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/services/room/clock.dart';
import 'package:foryou_music/services/room/follower.dart';
import 'package:foryou_music/services/room/player.dart';
import 'package:foryou_music/services/room/state.dart';

class FakePlayer implements RoomPlayer {
  FakePlayer(this.now, this.random, {required this.delay, required this.ppm});

  final double Function() now;
  final Random random;
  final int delay;
  final double ppm;

  @override
  void Function()? onEnded;

  @override
  void Function(int? id)? onSession;

  double _base = 0;
  double _since = 0;
  double _speed = 1;
  bool playing = false;
  bool deaf = false;
  int seeks = 0;
  final speeds = <double>[];

  double get heard {
    if (!playing || now() < _since) return _base;
    return _base + (now() - _since) * _speed * (1 + ppm);
  }

  void _rebase() {
    final at = heard;
    if (now() >= _since) {
      _base = at;
      _since = now();
    }
  }

  @override
  Future<bool> claim() async => true;

  @override
  Future<void> open(Uri source) async {}

  @override
  Future<void> play() async {
    _since = now() + delay + random.nextInt(24000);
    playing = true;
  }

  @override
  Future<void> pause() async {
    _base = heard;
    playing = false;
  }

  @override
  Future<void> seek(int position) async {
    seeks++;
    await Future<void>.delayed(Duration(milliseconds: 40 + random.nextInt(90)));
    _base = position.toDouble();
    _since = now();
  }

  @override
  Future<void> speed(double value) async {
    _rebase();
    _speed = value;
    speeds.add(value);
  }

  @override
  Future<void> volume(double value) async {}

  @override
  Future<Reading?> read() async {
    await Future<void>.delayed(const Duration(milliseconds: 80));
    if (!playing || deaf) return null;
    final noise = (random.nextDouble() - 0.5) * 3000;
    return Reading((heard + noise).round(), now().round());
  }

  @override
  Future<void> dispose() async {}
}

class Rig {
  Rig(this.async, int seed, {int delay = 90000, double ppm = 40e-6}) {
    final random = Random(seed);
    player = FakePlayer(() => now.toDouble(), random, delay: delay, ppm: ppm);
    follower = Follower(
      player: player,
      clock: RoomClock(leads: true, local: () => now),
      local: () => now,
      sleepUntil: (at) =>
          Future<void>.delayed(Duration(microseconds: max(0, at - now))),
    );
  }

  final FakeAsync async;
  late final FakePlayer player;
  late final Follower follower;

  int get now => async.elapsed.inMicroseconds;

  double errorAt(RoomState state) =>
      player.heard - state.positionAt(now) - follower.trim;

  void wait(int ms) => async.elapse(Duration(milliseconds: ms));
}

const song = RoomSong(
  id: 'song',
  owner: 'host',
  title: 'x',
  size: 1,
  ext: 'wav',
);

RoomState playingAt(Rig rig, {int position = 0, int wait = 900}) => RoomState(
  version: 2,
  song: song,
  playing: true,
  position: position,
  at: rig.now + wait * 1000,
);

void main() {
  test('the shared clock stays right even when messages travel unevenly', () {
    for (var seed = 0; seed < 40; seed++) {
      final random = Random(seed);
      const truth = 81234567;
      const ppm = 40e-6;
      final clock = RoomClock();
      var local = 1000000.0;
      double remoteAt(double t) => t * (1 + ppm) + truth;
      for (var burst = 0; burst < 30; burst++) {
        for (var i = 0; i < 6; i++) {
          final busy = burst < 3;
          double leg(double base) =>
              base +
              random.nextDouble() * 8000 +
              (random.nextDouble() < 0.2 ? random.nextDouble() * 90000 : 0);
          final up = leg(1200);
          final down = leg(1200) + (busy ? 60000 * random.nextDouble() : 0);
          clock.add(
            sent: local.round(),
            remote: remoteAt(local + up).round(),
            received: (local + up + down).round(),
          );
          local += 35000;
        }
        local += 2000000;
        final error = clock.toRoom(local.round()) - remoteAt(local);
        if (burst >= 3) {
          expect(error.abs(), lessThan(4000), reason: 'seed $seed');
        }
      }
    }
  });

  test('the opener leads the clock and never shifts', () {
    final clock = RoomClock(leads: true, local: () => 42)
      ..add(sent: 1, remote: 900, received: 3);
    expect(clock.now, 42);
    expect(clock.ready, isTrue);
  });

  test('a new song is tight within four seconds and stays tight', () {
    for (var seed = 0; seed < 30; seed++) {
      fakeAsync((async) {
        final rig = Rig(async, seed, ppm: seed.isEven ? 60e-6 : -60e-6);
        rig.follower.opened();
        final state = playingAt(rig);
        rig.follower.apply(state);
        rig.wait(900 + 4500);
        expect(rig.errorAt(state).abs(), lessThan(9000), reason: 'seed $seed');
        for (var i = 0; i < 180; i++) {
          rig.wait(1000);
          expect(
            rig.errorAt(state).abs(),
            lessThan(9000),
            reason: 'seed $seed second $i',
          );
        }
        expect(rig.player.seeks, 0);
      });
    }
  });

  test('warming up makes the first song start almost right', () {
    for (final delay in const [15000, 90000, 210000, 380000]) {
      fakeAsync((async) {
        final rig = Rig(async, 5, delay: delay);
        rig.follower.warm(Uri.parse('http://127.0.0.1/silence'));
        rig.wait(3000);
        expect(rig.player.playing, isFalse);
        rig.player._base = 0;
        rig.follower.opened();
        final state = playingAt(rig);
        rig.follower.apply(state);
        rig.wait(1500);
        expect(
          rig.errorAt(state).abs(),
          lessThan(30000),
          reason: 'delay $delay',
        );
        rig.wait(3500);
        expect(rig.errorAt(state).abs(), lessThan(9000));
        expect(rig.player.seeks, 2);
      });
    }
  });

  test('a slow device catches up without a long pause', () {
    fakeAsync((async) {
      final rig = Rig(async, 4, delay: 450000);
      rig.follower.opened();
      final state = playingAt(rig);
      rig.follower.apply(state);
      rig.wait(1700);
      expect(rig.errorAt(state), lessThan(-300000));
      rig.wait(1500);
      expect(rig.player.playing, isTrue);
      expect(rig.errorAt(state).abs(), lessThan(120000));
      rig.wait(5000);
      expect(rig.errorAt(state).abs(), lessThan(9000));
    });
  });

  test('joining in the middle, then pause and resume', () {
    fakeAsync((async) {
      final rig = Rig(async, 3);
      rig.wait(60000);
      rig.follower.opened();
      final middle = RoomState(
        version: 2,
        song: song,
        playing: true,
        at: rig.now - 47 * 1000 * 1000,
      );
      rig.follower.apply(middle);
      rig.wait(7000);
      expect(rig.errorAt(middle).abs(), lessThan(9000));
      final paused = RoomState(
        version: 3,
        song: song,
        position: middle.positionAt(rig.now),
        at: rig.now,
      );
      rig.follower.apply(paused);
      rig.wait(1000);
      expect(rig.player.playing, isFalse);
      expect(rig.player.heard.round(), paused.position);
      final again = playingAt(rig, position: paused.position);
      rig.follower.apply(again);
      rig.wait(5500);
      expect(rig.errorAt(again).abs(), lessThan(9000));
    });
  });

  test('a stall is fixed with one jump, then it is tight again', () {
    fakeAsync((async) {
      final rig = Rig(async, 8);
      rig.follower.opened();
      final state = playingAt(rig);
      rig.follower.apply(state);
      rig.wait(6000);
      rig.player._base -= 900000;
      rig.wait(12000);
      expect(rig.player.seeks, 1);
      expect(rig.errorAt(state).abs(), lessThan(9000));
    });
  });

  test('the ear offset moves the sound by exactly what was asked', () {
    fakeAsync((async) {
      final rig = Rig(async, 2);
      rig.follower.opened();
      final state = playingAt(rig);
      rig.follower.apply(state);
      rig.wait(6000);
      final before = rig.player.heard - state.positionAt(rig.now);
      rig.follower.retrim(40000, state);
      rig.wait(4000);
      final after = rig.player.heard - state.positionAt(rig.now);
      expect(after - before, closeTo(40000, 9000));
      expect(rig.player.speeds.last, 1);
    });
  });

  test('a player that never answers is reported once as stuck', () {
    fakeAsync((async) {
      final rig = Rig(async, 6);
      var stuck = 0;
      rig.follower
        ..onStuck = (() => stuck++)
        ..opened();
      rig.player.deaf = true;
      rig.follower.apply(playingAt(rig));
      rig.wait(10000);
      expect(stuck, 0);
      rig.wait(40000);
      expect(stuck, 1);
    });
  });
}
