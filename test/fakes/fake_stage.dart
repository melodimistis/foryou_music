import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:foryou_music/models/song.dart';
import 'package:foryou_music/providers/player_stage.dart';

class FakeStage extends ChangeNotifier implements PlayerStage {
  FakeStage(this.songs, {this.remote = false, this.mayLead = true});

  List<Song> songs;

  @override
  bool remote;

  @override
  bool mayLead;

  @override
  bool mayJump = true;

  @override
  bool isPlaying = true;

  @override
  bool ended = false;

  @override
  Duration position = Duration.zero;

  @override
  int revision = 1;

  final calls = <String>[];
  final offered = <List<Song>>[];
  final _positions = StreamController<Duration>.broadcast(sync: true);
  void Function()? onNext;

  void show(List<Song> songs) {
    this.songs = songs;
    revision++;
    notifyListeners();
  }

  void tell({bool? playing, bool? lead, Duration? at}) {
    isPlaying = playing ?? isPlaying;
    mayLead = lead ?? mayLead;
    position = at ?? position;
    notifyListeners();
    if (at != null) _positions.add(at);
  }

  @override
  Song? get current => songs.firstOrNull;

  @override
  List<Song> get queue => List.unmodifiable(songs);

  @override
  Duration get duration => Duration(milliseconds: current?.durationMs ?? 0);

  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  bool mayRemove(Song song) => song.id != current?.id && !song.borrowed;

  @override
  Future<void> play() async => calls.add('play');

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> next() async {
    calls.add('next');
    onNext?.call();
  }

  @override
  Future<void> seek(Duration position) async =>
      calls.add('seek ${position.inSeconds}');

  @override
  Future<void> jumpTo(int index) async => calls.add('jump $index');

  @override
  void removeAt(int index) => calls.add('remove $index');

  @override
  Future<void> offer(List<Song> songs) async => offered.add(songs);

  @override
  void dispose() {
    _positions.close();
    super.dispose();
  }
}

Song lent(String title, {String cover = ''}) => Song(
  id: 'room:$title',
  title: title,
  artist: 'Bima',
  uri: 'room:$title',
  sourceId: Song.roomSource,
  durationMs: 180000,
  coverKey: cover,
);
