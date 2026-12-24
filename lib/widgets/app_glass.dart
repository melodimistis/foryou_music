import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../app/theme.dart';

class AppGlass {
  AppGlass._();

  static const bar = LiquidGlassSettings(
    glassColor: Color(0x14FFFFFF),
    thickness: 18,
    blur: 8,
    saturation: 1,
    lightIntensity: 0.45,
    chromaticAberration: 0,
  );

  static const panel = LiquidGlassSettings(
    glassColor: Color(0x14FFFFFF),
    thickness: 18,
    blur: 14,
    saturation: 1,
    lightIntensity: 0.45,
    chromaticAberration: 0,
  );

  static const dockShade = 0.4;
  static const pillShade = 0.5;
  static const menuShade = 0.5;
  static const panelShade = 0.57;
  static const veil = Color(0x59000000);

  static Widget surface({
    required LiquidShape shape,
    required Widget child,
    LiquidGlassSettings settings = bar,
    double shade = 0,
  }) => GlassContainer(
    shape: shape,
    settings: settings,
    useOwnLayer: true,
    clipBehavior: Clip.antiAlias,
    child: shade == 0
        ? child
        : Material(
            color: AppColors.background.withValues(alpha: shade),
            child: child,
          ),
  );
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({super.key, required this.child, this.radius = 32});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: 'Inter'),
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(radius),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
          ),
        ),
        child: AppGlass.surface(
          shape: LiquidRoundedSuperellipse(borderRadius: radius),
          settings: AppGlass.panel,
          shade: AppGlass.panelShade,
          child: child,
        ),
      ),
    );
  }
}
