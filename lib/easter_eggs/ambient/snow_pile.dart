import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

enum SnowLay { cap, word }

class SnowNoise {
  const SnowNoise(this.seed);

  final int seed;

  double _at(int n) {
    final v = math.sin(n * 127.1 + seed * 311.7) * 43758.5453;
    return v - v.floorToDouble();
  }

  double call(double x) {
    final i = x.floor();
    final t = x - i;
    final s = t * t * (3 - 2 * t);
    return _at(i) + (_at(i + 1) - _at(i)) * s;
  }
}

class SnowRun {
  const SnowRun(this.from, this.to, this.left, this.right);

  final int from;
  final int to;
  final double left;
  final double right;
}

class SnowPile extends ChangeNotifier {
  SnowPile({
    required this.lay,
    required this.limit,
    this.locate,
    this.seed = 0,
    this.keep = 0,
  }) : _noise = SnowNoise(seed);

  static const cell = 2.0;
  static const maxCells = 420;
  static const visibleStep = 0.35;
  static const slump = 0.35;
  static const heaped = 1.4;
  static const slope = 1.0;
  static const cliff = 0.86;
  static const normal = 32.5;

  final SnowLay lay;
  final double limit;
  final int seed;
  final double keep;
  final Rect? Function()? locate;
  final SnowNoise _noise;

  Rect? area;
  double glow = 1;
  double width = 0;
  List<SnowRun> runs = const [];
  Float32List base = Float32List(0);
  Float32List caps = Float32List(0);
  Float32List _hang = Float32List(0);
  Float32List _pace = Float32List(0);
  Float32List _fill = Float32List(0);
  Float32List _next = Float32List(0);
  double _radius = -1;
  double _pending = 0;
  double _loose = 0;

  int get count => caps.length;

  double get step => count == 0 ? cell : width / count;

  double get scale => width <= 0 || area == null ? 1 : area!.width / width;

  double height(int i) {
    final own = _fill[i], hang = _hang[i];
    if (hang <= 0) return own * caps[i];
    return own * caps[i] * (1 - hang + hang * ease(own));
  }

  static double ease(double t) {
    final e = t.clamp(0.0, 1.0);
    return e * e * (3 - 2 * e);
  }

  double get tallest {
    var top = 0.0;
    for (var i = 0; i < count; i++) {
      top = math.max(top, height(i));
    }
    return top;
  }

  double get fullness {
    var all = 0.0, now = 0.0;
    for (var i = 0; i < count; i++) {
      all += caps[i];
      now += height(i);
    }
    return all <= 0 ? 0 : (now / all).clamp(0.0, 1.0);
  }

  void _size(double next) {
    final old = _fill;
    width = next;
    final cells = next <= 0 ? 0 : (next / cell).ceil().clamp(4, maxCells);
    base = Float32List(cells);
    caps = Float32List(cells);
    _hang = Float32List(cells);
    _pace = Float32List(cells);
    for (var i = 0; i < cells; i++) {
      _pace[i] = 0.6 + 0.8 * _noise(600 + i * 0.12);
    }
    _next = Float32List(cells);
    _fill = Float32List(cells);
    if (old.isEmpty) return;
    for (var i = 0; i < cells; i++) {
      _fill[i] = old[(i * old.length ~/ cells).clamp(0, old.length - 1)];
    }
  }

  void rest(double next, {double radius = 0, bool open = false}) {
    if (count > 0 && (next - width).abs() < 0.5 && radius == _radius) return;
    _radius = radius;
    _size(next);
    if (count == 0) return;
    final inset = open ? 0.0 : radius * (1 - cliff);
    final run = SnowRun(
      indexAt(inset),
      indexAt(next - inset),
      inset,
      next - inset,
    );
    runs = [run];
    for (var i = run.from; i <= run.to; i++) {
      final x = (i + 0.5) * step;
      final d = math.max(math.min(x, next - x), inset);
      final u = d < radius ? 1 - d / radius : 0.0;
      final lean = math.sqrt(1 - u * u);
      base[i] = radius * (1 - lean);
      final body = 0.72 * _noise(x / 105) + 0.28 * _noise(300 + x / 36);
      caps[i] = limit * math.pow(lean, 1.2) * (0.5 + 0.5 * body);
    }
  }

  void restOn(double next, double tall, Float32List tops) {
    _size(next);
    final found = <SnowRun>[];
    var first = -1, last = 0;
    for (var x = 0; x < tops.length; x++) {
      if (tops[x] > tall * 0.6) continue;
      if (first >= 0 && x - last > tall * 0.32) {
        found.add(_drape(tops, first, last + 1, tall));
        first = -1;
      }
      if (first < 0) first = x;
      last = x;
    }
    if (first >= 0) found.add(_drape(tops, first, last + 1, tall));
    runs = found;
  }

  SnowRun _drape(Float32List tops, int start, int end, double tall) {
    final over = tall * 0.045;
    final left = math.max(0.0, start - over);
    final right = math.min(width, end + over);
    final from = indexAt(left), to = indexAt(right - 0.01);
    final n = to - from + 1;
    final raw = _outline(tops, from, n, tall * 0.6);
    final reach = (tall * 0.25 / step).round();
    var line = _slide(_slide(raw, reach, math.min), reach, math.max);
    final fall = slope * step;
    for (var i = 1; i < n; i++) {
      line[i] = math.min(line[i], line[i - 1] + fall);
    }
    for (var i = n - 2; i >= 0; i--) {
      line[i] = math.min(line[i], line[i + 1] + fall);
    }
    final spread = tall * 0.2 / step;
    for (var pass = 0; pass < 2 * spread * spread; pass++) {
      line = smooth(line);
    }
    final thick = Float32List(n);
    for (var i = 0; i < n; i++) {
      final x = (from + i + 0.5) * step;
      final body = 0.75 * _noise(x / 52) + 0.25 * _noise(300 + x / 24);
      thick[i] = limit * tall / normal * (0.55 + 0.45 * body);
      line[i] = math.min(line[i], raw[i] + thick[i] - tall * 0.08);
    }
    for (var pass = 0; pass < 6; pass++) {
      line = smooth(line);
    }
    final cling = tall * 0.05;
    final away = Float32List(n);
    var under = Float32List(n);
    for (var i = 0; i < n; i++) {
      final held = raw[i] - line[i] <= cling;
      away[i] = held ? 0 : (i == 0 ? tall : away[i - 1] + step);
      under[i] = math.min(raw[i], line[i] + cling);
    }
    for (var i = n - 2; i >= 0; i--) {
      away[i] = math.min(away[i], away[i + 1] + step);
    }
    under = smooth(smooth(under));
    for (var i = 0; i < n; i++) {
      base[from + i] = under[i] + tall * 0.02;
      caps[from + i] = math.max(0, base[from + i] - line[i] + thick[i]);
      _hang[from + i] = ease(away[i] / (tall * 0.16));
    }
    return SnowRun(from, to, left, right);
  }

  Float32List _outline(Float32List tops, int from, int n, double low) {
    final raw = Float32List(n)..fillRange(0, n, double.infinity);
    for (var i = 0; i < n; i++) {
      final to = math.min(tops.length, ((from + i + 1) * step).ceil());
      for (var x = ((from + i) * step).floor(); x < to; x++) {
        if (tops[x] <= low) raw[i] = math.min(raw[i], tops[x]);
      }
    }
    var last = -1;
    for (var i = 0; i < n; i++) {
      if (!raw[i].isFinite) continue;
      for (var k = last + 1; k < i; k++) {
        raw[k] = last < 0
            ? raw[i]
            : raw[last] + (raw[i] - raw[last]) * (k - last) / (i - last);
      }
      last = i;
    }
    for (var k = last + 1; k < n && last >= 0; k++) {
      raw[k] = raw[last];
    }
    return raw;
  }

  static Float32List _slide(
    Float32List line,
    int reach,
    double Function(double, double) pick,
  ) {
    final n = line.length;
    final out = Float32List(n);
    for (var i = 0; i < n; i++) {
      var best = line[i];
      final to = math.min(n - 1, i + reach);
      for (var k = math.max(0, i - reach); k <= to; k++) {
        best = pick(best, line[k]);
      }
      out[i] = best;
    }
    return out;
  }

  static Float32List smooth(Float32List line) {
    final n = line.length;
    final out = Float32List(n);
    for (var i = 0; i < n; i++) {
      final a = line[math.max(0, i - 1)], b = line[math.min(n - 1, i + 1)];
      out[i] = (a + b) / 4 + line[i] / 2;
    }
    return out;
  }

  void _changed(double most) {
    _pending += most;
    if (_pending < visibleStep) return;
    _pending = 0;
    notifyListeners();
  }

  void fill(double share) {
    for (var i = 0; i < count; i++) {
      _fill[i] = math.max(_fill[i], share);
    }
    notifyListeners();
  }

  void grow(double share) {
    var most = 0.0;
    for (var i = 0; i < count; i++) {
      final room = 1 - _fill[i];
      final add = room > 0
          ? math.min(room, share * _pace[i])
          : math.max(room, share * (room * 2 - 0.5));
      _fill[i] += add;
      most = math.max(most, (add * caps[i]).abs());
    }
    _changed(most);
  }

  void relax(double dt) {
    if (_loose <= 0) return;
    _loose -= dt;
    final share = math.min(0.3, 18 * dt);
    var most = 0.0;
    for (var i = 0; i < count; i++) {
      final own = _fill[i];
      final a = i > 0 && caps[i - 1] > 0 ? _fill[i - 1] : own;
      final b = i + 1 < count && caps[i + 1] > 0 ? _fill[i + 1] : own;
      final move = share * (a + b - 2 * own);
      _next[i] = own + move;
      most = math.max(most, (move * caps[i]).abs());
    }
    final old = _fill;
    _fill = _next;
    _next = old;
    _changed(most);
  }

  int indexAt(double x) => (x / width * count).floor().clamp(0, count - 1);

  double heightAt(double x) => count == 0 ? 0 : height(indexAt(x));

  double baseAt(double x) => count == 0 ? 0 : base[indexAt(x)];

  double surfaceAt(double x) => baseAt(x) - heightAt(x);

  bool holds(double x) =>
      count > 0 && x >= 0 && x <= width && caps[indexAt(x)] > 0;

  void _add(
    double x,
    double Function(double away) lift,
    double reach, {
    double most = heaped,
  }) {
    if (count == 0) return;
    for (var i = indexAt(x - reach); i <= indexAt(x + reach); i++) {
      if (caps[i] <= 0) continue;
      final more = lift((i + 0.5) * step - x) / math.max(caps[i], 3);
      _fill[i] = math.max(_fill[i], math.min(most, _fill[i] + more));
    }
    _loose = slump;
  }

  void land(double x, double amount) {
    const wide = 4.0;
    _add(x, (d) => amount * math.exp(-d * d / (2 * wide * wide)), wide * 2.5);
    _changed(amount);
  }

  void heap(double x, double volume, {double wide = 7, double most = heaped}) {
    final tall = volume / (wide * math.sqrt(2 * math.pi));
    _add(
      x,
      (d) => tall * math.exp(-d * d / (2 * wide * wide)),
      wide * 2.5,
      most: most,
    );
    notifyListeners();
  }

  double take(double x, double reach) {
    if (count == 0) return 0;
    var taken = 0.0;
    final far = reach * 1.4, near = reach * 0.5;
    for (var i = indexAt(x - far); i <= indexAt(x + far); i++) {
      final d = ((i + 0.5) * step - x).abs();
      final e = ((far - d) / (far - near)).clamp(0.0, 1.0);
      final own = _fill[i];
      if (own <= keep) continue;
      final share = ease(e) * (own - keep) / own;
      taken += height(i) * share * step;
      _fill[i] = own * (1 - share);
    }
    if (taken > 0) {
      _loose = slump;
      notifyListeners();
    }
    return taken;
  }

  void thin(double share) {
    for (var i = 0; i < count; i++) {
      _fill[i] *= 1 - share;
    }
    notifyListeners();
  }
}
