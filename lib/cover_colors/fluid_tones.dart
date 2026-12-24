import 'package:flutter/painting.dart';

import 'cover_palette.dart';

class FluidTones {
  const FluidTones({required this.ink, required this.rim, required this.glow});

  factory FluidTones.of(CoverPalette palette) {
    final ranked = [for (final c in palette.colors) HSLColor.fromColor(c)]
      ..sort((a, b) => _pull(b).compareTo(_pull(a)));
    final glow = ranked.first;
    final rim = ranked[1];
    return FluidTones(
      ink: _lit(rim.withSaturation(rim.saturation * 0.6), inkLight),
      rim: _lit(rim.withSaturation(rim.saturation * 0.7), rimLight),
      glow: _lit(
        glow.withSaturation(glow.saturation * 0.85),
        glowLightOf(glow),
      ),
    );
  }

  static const inkLight = 0.003;
  static const rimLight = 0.07;
  static const glowLight = 0.43;
  static const vividLight = 0.17;

  final Color ink;
  final Color rim;
  final Color glow;

  static double glowLightOf(HSLColor c) {
    final own = c.withLightness(0.62).toColor().computeLuminance();
    final vivid = ((c.saturation - 0.2) / 0.35).clamp(0.0, 1.0);
    return glowLight + (own.clamp(vividLight, glowLight) - glowLight) * vivid;
  }

  static double _pull(HSLColor c) => c.saturation * 0.7 + c.lightness * 0.6;

  static Color _lit(HSLColor c, double target) {
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 18; i++) {
      final mid = (low + high) / 2;
      if (c.withLightness(mid).toColor().computeLuminance() < target) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return c.withLightness(high).toColor();
  }

  static FluidTones lerp(FluidTones a, FluidTones b, double t) => FluidTones(
    ink: Color.lerp(a.ink, b.ink, t)!,
    rim: Color.lerp(a.rim, b.rim, t)!,
    glow: Color.lerp(a.glow, b.glow, t)!,
  );

  @override
  bool operator ==(Object other) =>
      other is FluidTones &&
      other.ink == ink &&
      other.rim == rim &&
      other.glow == glow;

  @override
  int get hashCode => Object.hash(ink, rim, glow);
}
