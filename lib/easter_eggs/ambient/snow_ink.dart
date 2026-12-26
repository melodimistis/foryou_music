import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../egg_entry.dart';
import 'snow_pile.dart';

class SnowInk {
  SnowInk({required this.color, required this.shade});

  static SnowInk of(SnowPiece piece) {
    final last = _last;
    if (last != null &&
        last.color == piece.color &&
        last.shade == piece.shade) {
      return last;
    }
    return _last = SnowInk(color: piece.color, shade: piece.shade);
  }

  static SnowInk? _last;

  static const _rows = 7;
  static const _shadeAt = [0.0, 0.0, 0.1, 0.62, 0.62];
  static const _slices = 44;
  static const dusting = 2.8;

  final Color color;
  final Color shade;

  late final _light = _split(color);
  late final _dark = _split(shade);
  static final _plain = Paint()..color = const Color(0xFFFFFFFF);

  Float32List _at = Float32List(0);
  Int32List _ink = Int32List(0);
  int _columns = 0;

  static (int, int, int) _split(Color c) =>
      ((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round());

  int _mix(double dark, double alpha) {
    int part(int a, int b) => (a + (b - a) * dark).round();
    return ((alpha.clamp(0.0, 1.0) * 255).round() << 24) |
        (part(_light.$1, _dark.$1) << 16) |
        (part(_light.$2, _dark.$2) << 8) |
        part(_light.$3, _dark.$3);
  }

  void begin(int columns) {
    _columns = 0;
    final need = columns * _rows;
    if (_ink.length >= need) return;
    _ink = Int32List(need);
    _at = Float32List(need * 2);
  }

  void column(
    double x,
    double top,
    double under, {
    double light = 1,
    double soft = 1,
    double shadow = 0,
    double reach = 4,
    double depth = 7,
  }) {
    final thick = under - top;
    final alpha = light * SnowPile.ease(thick / dusting);
    final deep = (thick / depth).clamp(0.0, 1.0);
    final ys = [
      under,
      under + reach,
      top - soft,
      top + soft * 0.35,
      top + thick * 0.55,
      under,
      under + soft * 0.7,
    ];
    var k = _columns * _rows;
    for (var r = 0; r < _rows; r++, k++) {
      _at[k * 2] = x;
      _at[k * 2 + 1] = ys[r];
      _ink[k] = switch (r) {
        0 => (alpha * shadow * deep * 255).round() << 24,
        1 => 0,
        _ => _mix(_shadeAt[r - 2] * deep, r == 2 || r == 6 ? 0 : alpha),
      };
    }
    _columns++;
  }

  static final _orders = <int, Uint16List>{};

  static Uint16List _order(int columns) {
    final known = _orders[columns];
    if (known != null) return known;
    final out = Uint16List((columns - 1) * (_rows - 2) * 6);
    var k = 0;
    for (final r in const [0, 2, 3, 4, 5]) {
      for (var c = 0; c < columns - 1; c++) {
        final a = c * _rows + r, b = a + 1, d = a + _rows, e = d + 1;
        out
          ..[k++] = a
          ..[k++] = b
          ..[k++] = d
          ..[k++] = b
          ..[k++] = e
          ..[k++] = d;
      }
    }
    if (_orders.length > 200) _orders.clear();
    return _orders[columns] = out;
  }

  void end(Canvas canvas) {
    if (_columns < 2) return;
    final n = _columns * _rows;
    final sheet = ui.Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_at, 0, n * 2),
      colors: Int32List.sublistView(_ink, 0, n),
      indices: _order(_columns),
    );
    canvas.drawVertices(sheet, BlendMode.dst, _plain);
    sheet.dispose();
  }

  static const _ends = [0.0, 0.03, 0.11, 0.25, 0.46];

  void drift(
    Canvas canvas, {
    required List<SnowRun> runs,
    required double step,
    required double Function(int i) under,
    required double Function(int i) tall,
    double Function(int i)? light,
    double soft = 1,
    double shadow = 0,
    double reach = 4,
    double depth = 7,
    double left = 0,
    double blunt = 6,
  }) {
    for (final run in runs) {
      final bend = math.min(blunt, (run.right - run.left) / 2);
      void add(double x) {
        final at = (x / step - 0.5).clamp(run.from * 1.0, run.to * 1.0);
        final i = at.floor(), next = math.min(i + 1, run.to);
        double mix(double Function(int i) of) =>
            of(i) + (of(next) - of(i)) * (at - i);
        final d = math.min(x - run.left, run.right - x);
        final e = bend <= 0 ? 1.0 : (d / bend).clamp(0.0, 1.0);
        final share = math.sqrt(e * (2 - e));
        final full = mix(tall);
        final base = mix(under) - full * (1 - share) * 0.35;
        column(
          left + x,
          base - full * share,
          base,
          light: light == null ? 1 : mix(light),
          soft: soft,
          shadow: shadow,
          reach: reach,
          depth: depth,
        );
      }

      begin(run.to - run.from + 1 + _ends.length * 2);
      for (final e in _ends) {
        add(run.left + e * bend);
      }
      final from = run.left + _ends.last * bend + 0.2;
      final to = run.right - _ends.last * bend - 0.2;
      for (var i = run.from; i <= run.to; i++) {
        final x = (i + 0.5) * step;
        if (x > from && x < to) add(x);
      }
      for (final e in _ends.reversed) {
        add(run.right - e * bend);
      }
      end(canvas);
    }
  }

  static double lump(double turn, [double rough = 1]) =>
      1 +
      rough *
          (0.018 * math.sin(2 * turn + 0.6) +
              0.014 * math.sin(3 * turn + 2.1) +
              0.008 * math.sin(5 * turn + 4.4));

  static Uint16List? _fan;

  static Uint16List _ballOrder() {
    final known = _fan;
    if (known != null) return known;
    final out = <int>[];
    for (var i = 0; i < _slices; i++) {
      final next = (i + 1) % _slices;
      out.addAll([0, 1 + i, 1 + next]);
      for (var ring = 0; ring < 3; ring++) {
        final a = 1 + ring * _slices + i, b = 1 + ring * _slices + next;
        out.addAll([a, a + _slices, b, b, a + _slices, b + _slices]);
      }
    }
    return _fan = Uint16List.fromList(out);
  }

  void ball(
    Canvas canvas,
    Offset at,
    double radius,
    double angle, {
    double sag = 0,
    double rough = 1,
  }) {
    if (radius < 0.8) return;
    final edge = 1 - 0.7 / radius;
    final rings = [
      math.min(0.5, edge * 0.55),
      math.min(0.82, edge * 0.86),
      edge,
      1 + 0.6 / radius,
    ];
    final spots = Float32List((1 + _slices * rings.length) * 2);
    final inks = Int32List(1 + _slices * rings.length);
    spots[0] = at.dx;
    spots[1] = at.dy;
    inks[0] = _mix(0.04, 1);
    var k = 1;
    for (final (ring, share) in rings.indexed) {
      for (var i = 0; i < _slices; i++, k++) {
        final turn = i / _slices * math.pi * 2;
        final reach = radius * share * lump(turn - angle, rough);
        final x = math.cos(turn) * share, y = math.sin(turn) * share;
        final wide = 1 + 0.9 * sag * (0.55 + 0.45 * math.sin(turn));
        final tall = 1 - (y > 0 ? 0.85 : 0.75) * sag;
        final blunt = 1 + 0.55 * sag * math.pow(math.sin(turn), 2);
        spots[k * 2] = at.dx + math.cos(turn) * reach * wide * blunt;
        spots[k * 2 + 1] = at.dy + math.sin(turn) * reach * tall;
        final dark =
            SnowPile.ease((x * 0.62 + y * 0.78 - 0.15) / 0.95) *
            0.85 *
            (1 - sag);
        inks[k] = _mix(dark, ring == 3 ? 0 : 1);
      }
    }
    final sheet = ui.Vertices.raw(
      VertexMode.triangles,
      spots,
      colors: inks,
      indices: _ballOrder(),
    );
    canvas.drawVertices(sheet, BlendMode.dst, _plain);
    sheet.dispose();
    final marks = (1 - sag * 2.5) * SnowPile.ease((radius - 5) / 6);
    if (marks <= 0) return;
    final dents = [
      for (var i = 0; i < 5; i++)
        at + Offset.fromDirection(angle + i * 2.4, radius * (0.2 + 0.11 * i)),
    ];
    haze(canvas, dents, radius * 0.05, radius * 0.34, _mix(1, 0.3 * marks));
  }

  static const _rays = 10;
  static final _spokes = [
    for (var i = 0; i < _rays; i++)
      Offset.fromDirection(i / _rays * math.pi * 2),
  ];

  void dots(
    Canvas canvas,
    List<Offset> at,
    double size,
    double alpha, {
    List<double>? sizes,
  }) => haze(canvas, at, size * 0.3, size * 0.78, _mix(0, alpha), sizes: sizes);

  void haze(
    Canvas canvas,
    List<Offset> at,
    double inner,
    double outer,
    int ink, {
    List<double>? sizes,
  }) {
    if (at.isEmpty) return;
    const each = 1 + _rays * 2;
    final spots = Float32List(at.length * each * 2);
    final inks = Int32List(at.length * each);
    final order = Uint16List(at.length * _rays * 9);
    var v = 0, k = 0;
    void put(double x, double y, int color) {
      spots[v * 2] = x;
      spots[v * 2 + 1] = y;
      inks[v++] = color;
    }

    for (final (n, p) in at.indexed) {
      final c = v;
      final near = inner * (sizes?[n] ?? 1), far = outer * (sizes?[n] ?? 1);
      put(p.dx, p.dy, ink);
      for (final s in _spokes) {
        put(p.dx + s.dx * near, p.dy + s.dy * near, ink);
      }
      for (final s in _spokes) {
        put(p.dx + s.dx * far, p.dy + s.dy * far, ink & 0xFFFFFF);
      }
      for (var i = 0; i < _rays; i++) {
        final n = (i + 1) % _rays;
        final a = c + 1 + i, b = c + 1 + n, d = a + _rays, e = b + _rays;
        for (final index in [c, a, b, a, d, b, b, d, e]) {
          order[k++] = index;
        }
      }
    }
    final sheet = ui.Vertices.raw(
      VertexMode.triangles,
      spots,
      colors: inks,
      indices: order,
    );
    canvas.drawVertices(sheet, BlendMode.dst, _plain);
    sheet.dispose();
  }
}
