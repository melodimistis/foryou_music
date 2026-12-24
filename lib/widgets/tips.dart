import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/notice_controller.dart';
import '../providers/settings_controller.dart';
import '../l10n/l10n.dart';

enum Tip {
  closePlayer(Icons.swipe_down_rounded),
  swipeCover(Icons.swipe_rounded),
  songMenu(Icons.touch_app_outlined),
  playOptions(Icons.touch_app_outlined);

  const Tip(this.icon);

  final IconData icon;

  String touch(AppLocalizations l) => switch (this) {
    closePlayer => l.tipClosePlayer,
    swipeCover => l.tipSwipeCover,
    songMenu => l.tipSongMenuTouch,
    playOptions => l.tipPlayOptionsTouch,
  };

  String? pointer(AppLocalizations l) => switch (this) {
    closePlayer || swipeCover => null,
    songMenu => l.tipSongMenuPointer,
    playOptions => l.tipPlayOptionsPointer,
  };

  static bool get onTouch =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  String? message(AppLocalizations l) => onTouch ? touch(l) : pointer(l);

  static const delay = Duration(milliseconds: 700);
  static const duration = Duration(seconds: 4);

  bool showOnce(BuildContext context) {
    final settings = context.read<SettingsController?>();
    final notices = context.read<NoticeController?>();
    final text = message(context.l);
    if (settings == null || notices == null || text == null) return false;
    if (!settings.onboarded || settings.tipSeen(name)) return false;
    unawaited(settings.markTipSeen(name));
    Future<void>.delayed(delay, () {
      notices.show(text, icon: icon, duration: duration);
    });
    return true;
  }
}
