import 'dart:math';

import 'song.dart';

enum NormalizationMode {
  off,
  track,
  album;

  static NormalizationMode named(String? name) => NormalizationMode.values
      .firstWhere((m) => m.name == name, orElse: () => NormalizationMode.off);

  double? decibelsFor(Song song) => switch (this) {
    NormalizationMode.off => null,
    NormalizationMode.track => song.trackGain ?? song.albumGain,
    NormalizationMode.album => song.albumGain ?? song.trackGain,
  };

  double factorFor(Song song) {
    final db = decibelsFor(song);
    if (db == null || !db.isFinite || db >= 0) return 1;
    return pow(10, db / 20).toDouble();
  }
}
