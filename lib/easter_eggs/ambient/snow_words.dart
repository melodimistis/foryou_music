import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

class SnowWord {
  const SnowWord(this.text, {this.progress = 1, this.shift = 0});

  final String text;
  final double progress;
  final double shift;
}

typedef _Key = (String, TextStyle, TextScaler);

class WordTops {
  const WordTops(this.size, this.tops, {this.ends = const []});

  factory WordTops.flat(Size size) => WordTops(
    size,
    Float32List(size.width.ceil())
      ..fillRange(0, size.width.ceil(), size.height * flatTop),
  );

  static const flatTop = 0.3;
  static const maxKnown = 800;
  static const batch = 12;
  static const maxAtOnce = 48;
  static const pad = 4;
  static const _pad = 3;
  static const _faint = 40;

  final Size size;
  final Float32List tops;
  final List<double> ends;

  static final ready = ValueNotifier<int>(0);
  static final _known = <_Key, WordTops>{};
  static final _asked = <_Key>{};
  static final _later = <_Key>{};
  static bool _busy = false;

  static int get known => _known.length;

  static WordTops? of(String text, TextStyle style, TextScaler scaler) {
    final key = (text, style, scaler);
    final known = _known[key];
    if (known == null && _asked.add(key)) _start();
    return known;
  }

  static void warm(Iterable<String> words, TextStyle style, TextScaler scaler) {
    for (final text in words) {
      final key = (text, style, scaler);
      if (!_known.containsKey(key)) _later.add(key);
    }
  }

  static void next() {
    if (_busy || _later.isEmpty) return;
    final keys = _later.take(batch).toList();
    _later.removeAll(keys);
    _asked.addAll(keys.where((k) => !_known.containsKey(k)));
    if (_asked.isNotEmpty) _start();
  }

  static void _start() {
    if (_busy) return;
    _busy = true;
    scheduleMicrotask(_measure);
  }

  static Future<void> _measure() async {
    try {
      while (_asked.isNotEmpty) {
        final keys = _asked.take(maxAtOnce).toList();
        if (_known.length > maxKnown) _known.clear();
        await _read(keys);
        _asked.removeAll(keys);
        ready.value++;
      }
    } finally {
      _busy = false;
    }
  }

  static Future<void> _read(List<_Key> keys) async {
    final painters = [
      for (final (text, style, scaler) in keys)
        TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout(),
    ];
    var wide = 1.0;
    var tall = 0;
    final rows = <int>[];
    for (final p in painters) {
      rows.add(tall);
      wide = math.max(wide, p.width);
      tall += p.height.ceil() + _pad;
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (i, p) in painters.indexed) {
      p.paint(canvas, Offset(_pad.toDouble(), rows[i].toDouble()));
    }
    final picture = recorder.endRecording();
    final across = wide.ceil() + _pad * 2;
    ByteData? pixels;
    try {
      final image = await picture.toImage(across, math.max(1, tall));
      if (image.width == across) pixels = await image.toByteData();
      image.dispose();
    } on Exception {
      pixels = null;
    }
    picture.dispose();
    for (final (i, p) in painters.indexed) {
      _known[keys[i]] = pixels == null
          ? WordTops.flat(p.size)
          : WordTops(p.size, _scan(pixels, across, rows[i], p.size));
      p.dispose();
    }
  }

  static Float32List _scan(ByteData pixels, int across, int row, Size size) {
    final tops = Float32List(size.width.ceil());
    final tall = size.height.ceil();
    for (var x = 0; x < tops.length; x++) {
      tops[x] = double.infinity;
      for (var y = 0; y < tall; y++) {
        final alpha = pixels.getUint8(((row + y) * across + x + _pad) * 4 + 3);
        if (alpha < _faint) continue;
        tops[x] = y + 1 - alpha / 255;
        break;
      }
    }
    return tops;
  }

  static WordTops? joined(
    List<SnowWord> words,
    TextStyle style,
    TextScaler scaler,
  ) {
    final parts = [for (final w in words) of(w.text, style, scaler)];
    if (parts.contains(null)) return null;
    var wide = pad * 2.0, tall = 0.0;
    for (final p in parts) {
      wide += p!.size.width;
      tall = math.max(tall, p.size.height);
    }
    final tops = Float32List(wide.ceil())
      ..fillRange(0, wide.ceil(), double.infinity);
    var from = pad.toDouble();
    final ends = <double>[];
    for (final p in parts) {
      final start = from.round();
      for (var x = 0; x < p!.tops.length && start + x < tops.length; x++) {
        tops[start + x] = math.min(tops[start + x], p.tops[x]);
      }
      from += p.size.width;
      ends.add(from);
    }
    return WordTops(Size(wide, tall), tops, ends: ends);
  }
}
