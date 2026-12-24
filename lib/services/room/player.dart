class Reading {
  const Reading(this.position, this.at);

  final int position;
  final int at;
}

abstract class RoomPlayer {
  void Function()? onEnded;

  void Function(int? id)? onSession;

  Future<bool> claim();

  Future<void> open(Uri source);

  Future<void> play();

  Future<void> pause();

  Future<void> seek(int position);

  Future<void> speed(double value);

  Future<void> volume(double value);

  Future<Reading?> read();

  Future<void> dispose();
}
