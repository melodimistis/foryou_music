import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../services/covers/cover_store.dart';

class CoverPalette {
  const CoverPalette(this.colors);

  final List<Color> colors;

  static const sample = 24;
  static const count = 3;
  static const fallback = CoverPalette([
    Color(0xFF2E2E2E),
    Color(0xFF1C1C1C),
    Color(0xFF3C3C3C),
  ]);

  static final _cache = <String, CoverPalette>{};

  static CoverPalette? cached(String coverKey) => _cache[coverKey];

  static Future<CoverPalette> load(String coverKey) async {
    final hit = _cache[coverKey];
    if (hit != null) return hit;
    final file = CoverStore.fileFor(coverKey);
    if (file == null) return fallback;
    try {
      final codec = await ui.instantiateImageCodec(
        await file.readAsBytes(),
        targetWidth: sample,
        targetHeight: sample,
      );
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData();
      frame.image.dispose();
      codec.dispose();
      if (data == null) return fallback;
      return _cache[coverKey] = fromRgba(data.buffer.asUint8List());
    } catch (_) {
      return fallback;
    }
  }

  static CoverPalette fromRgba(Uint8List rgba) {
    final buckets = <int, ({int n, double r, double g, double b})>{};
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      if (rgba[i + 3] < 128) continue;
      final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
      final key = (r >> 5) << 6 | (g >> 5) << 3 | (b >> 5);
      final old = buckets[key];
      buckets[key] = old == null
          ? (n: 1, r: r.toDouble(), g: g.toDouble(), b: b.toDouble())
          : (n: old.n + 1, r: old.r + r, g: old.g + g, b: old.b + b);
    }
    if (buckets.isEmpty) return fallback;
    final ranked = [
      for (final v in buckets.values)
        (
          color: Color.fromARGB(
            255,
            (v.r / v.n).round(),
            (v.g / v.n).round(),
            (v.b / v.n).round(),
          ),
          n: v.n,
        ),
    ];
    double score(({Color color, int n}) e) {
      final dim = HSLColor.fromColor(e.color).lightness < 0.08;
      return e.n * (0.35 + vividness(e.color)) * (dim ? 0.3 : 1);
    }

    ranked.sort((a, b) => score(b).compareTo(score(a)));
    final picked = <Color>[];
    for (final e in ranked) {
      if (picked.every((p) => distance(p, e.color) > 0.18)) {
        picked.add(e.color);
      }
      if (picked.length == count) break;
    }
    while (picked.length < count) {
      final base = HSLColor.fromColor(picked.last);
      picked.add(
        base.withLightness((base.lightness * 0.6).clamp(0, 1)).toColor(),
      );
    }
    return CoverPalette([for (final c in picked) tame(c)]);
  }

  static double distance(Color a, Color b) {
    final dr = a.r - b.r, dg = a.g - b.g, db = a.b - b.b;
    return (dr * dr + dg * dg + db * db) / 3;
  }

  static double vividness(Color c) {
    final hsl = HSLColor.fromColor(c);
    if (hsl.lightness <= 0.5) return hsl.saturation;
    final chroma = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
    return hsl.saturation * min(1, chroma / 0.05);
  }

  static Color tame(Color c) {
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withLightness(hsl.lightness.clamp(0.18, 0.46))
        .withSaturation((vividness(c) * 0.9).clamp(0, 0.75))
        .toColor();
  }
}
