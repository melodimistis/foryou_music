import 'dart:async';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../pages/room.dart';
import '../providers/player_controller.dart';
import 'room_sheets.dart';

typedef SideSlot = ({String tip, IconData icon, bool on, VoidCallback onTap});

({SideSlot left, SideSlot right}) sideSlots(BuildContext context) {
  final l = context.l;
  final player = context.read<PlayerController>();
  final (staged, shuffle, repeat) = context
      .select<PlayerController, (bool, bool, RepeatMode)>(
        (p) => (p.onStage, p.shuffle, p.repeat),
      );
  if (staged) {
    return (
      left: (
        tip: l.room,
        icon: Icons.groups_rounded,
        on: true,
        onTap: () => RoomPage.open(context),
      ),
      right: (
        tip: l.roomShare,
        icon: Icons.add_rounded,
        on: true,
        onTap: () => unawaited(showShareSheet(context)),
      ),
    );
  }
  return (
    left: (
      tip: l.shuffle,
      icon: Icons.shuffle_rounded,
      on: shuffle,
      onTap: player.toggleShuffle,
    ),
    right: (
      tip: switch (repeat) {
        RepeatMode.off => l.repeatOff,
        RepeatMode.all => l.repeatAll,
        RepeatMode.one => l.repeatOne,
      },
      icon: repeat == RepeatMode.one
          ? Icons.repeat_one_rounded
          : Icons.repeat_rounded,
      on: repeat != RepeatMode.off,
      onTap: player.cycleRepeat,
    ),
  );
}
