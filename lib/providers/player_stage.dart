import 'package:flutter/foundation.dart';

import '../models/song.dart';

abstract class PlayerStage implements Listenable {
  Song? get current;

  List<Song> get queue;

  bool get isPlaying;

  bool get ended;

  Duration get position;

  Duration get duration;

  Stream<Duration> get positions;

  int get revision;

  bool get remote;

  bool get mayLead;

  bool get mayJump;

  bool mayRemove(Song song);

  Future<void> play();

  Future<void> pause();

  Future<void> next();

  Future<void> seek(Duration position);

  Future<void> jumpTo(int index);

  void removeAt(int index);

  Future<void> offer(List<Song> songs);
}
