import 'dart:ui';

abstract interface class WindowPrefs {
  bool get systemFrame;
  bool get playerDetached;
  bool get playerOnTop;
  Size? get playerWindowSize;
  Offset? get playerWindowPosition;

  Future<void> setPlayerWindow({
    bool? detached,
    bool? onTop,
    Size? size,
    Offset? position,
  });
}

class MemoryWindowPrefs implements WindowPrefs {
  MemoryWindowPrefs({
    this.systemFrame = false,
    this.playerDetached = false,
    this.playerOnTop = false,
    this.playerWindowSize,
    this.playerWindowPosition,
  });

  @override
  bool systemFrame;
  @override
  bool playerDetached;
  @override
  bool playerOnTop;
  @override
  Size? playerWindowSize;
  @override
  Offset? playerWindowPosition;

  @override
  Future<void> setPlayerWindow({
    bool? detached,
    bool? onTop,
    Size? size,
    Offset? position,
  }) async {
    playerDetached = detached ?? playerDetached;
    playerOnTop = onTop ?? playerOnTop;
    playerWindowSize = size ?? playerWindowSize;
    playerWindowPosition = position ?? playerWindowPosition;
  }
}
