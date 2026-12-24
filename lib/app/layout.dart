import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum AppLayout {
  phone,
  mini,
  desktop;

  static const desktopFrom = 840.0;
  static const miniFrom = 560.0;
  static const miniBelow = 480.0;

  static AppLayout of(Size size) {
    if (size.height < miniBelow && size.width >= miniFrom) return mini;
    return size.width >= desktopFrom ? desktop : phone;
  }

  static AppLayout on(BuildContext context) => of(MediaQuery.sizeOf(context));
}

double roomForText(BuildContext context, double room) =>
    room * math.max(1, MediaQuery.textScalerOf(context).scale(14) / 14);
