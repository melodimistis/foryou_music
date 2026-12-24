import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../services/yoru_lines.dart';

class QuarterBuilder extends StatefulWidget {
  const QuarterBuilder({super.key, required this.builder, this.clock});

  final Widget Function(BuildContext context, DateTime now) builder;
  final DateTime Function()? clock;

  static Duration untilNext(DateTime now) =>
      quarterOf(now).add(yoruLineStep).difference(now) +
      const Duration(milliseconds: 500);

  @override
  State<QuarterBuilder> createState() => _QuarterBuilderState();
}

class _QuarterBuilderState extends State<QuarterBuilder> {
  Timer? _timer;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(QuarterBuilder.untilNext(_now()), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now());
}

class TypingText extends StatefulWidget {
  const TypingText(
    this.text, {
    super.key,
    required this.style,
    this.maxLines,
    this.overflow,
  });

  static const erasePerChar = Duration(milliseconds: 14);
  static const typePerChar = Duration(milliseconds: 34);
  static const maxErase = Duration(milliseconds: 360);
  static const maxType = Duration(milliseconds: 1400);
  static const caret = '\u258F';

  final String text;
  final TextStyle style;
  final int? maxLines;
  final TextOverflow? overflow;

  static (Duration, Duration) timing(String from, String to) {
    Duration scaled(Duration per, int n, Duration cap) =>
        Duration(microseconds: min(per.inMicroseconds * n, cap.inMicroseconds));
    return (
      scaled(erasePerChar, from.characters.length, maxErase),
      scaled(typePerChar, to.characters.length, maxType),
    );
  }

  @override
  State<TypingText> createState() => _TypingTextState();
}

class _TypingTextState extends State<TypingText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  String _from = '';
  late String _to = widget.text;
  Duration _erase = Duration.zero;

  @override
  void didUpdateWidget(TypingText old) {
    super.didUpdateWidget(old);
    if (_to == widget.text) return;
    _from = _visible().$1;
    _to = widget.text;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
      return;
    }
    final (erase, type) = TypingText.timing(_from, _to);
    _erase = erase;
    _c
      ..duration = erase + type
      ..forward(from: 0);
  }

  (String, bool) _visible() {
    final total = _c.duration ?? Duration.zero;
    if (!_c.isAnimating || total == Duration.zero) return (_to, false);
    final at = total * _c.value;
    if (at < _erase) {
      final left = 1 - at.inMicroseconds / max(1, _erase.inMicroseconds);
      final chars = _from.characters;
      return (chars.take((chars.length * left).ceil()).toString(), true);
    }
    final typed =
        (at - _erase).inMicroseconds / max(1, (total - _erase).inMicroseconds);
    final chars = _to.characters;
    return (chars.take((chars.length * typed).floor()).toString(), true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: _to,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final (shown, typing) = _visible();
            return Text.rich(
              TextSpan(
                text: shown,
                children: [
                  if (typing)
                    TextSpan(
                      text: TypingText.caret,
                      style: TextStyle(
                        color: widget.style.color?.withValues(alpha: 0.6),
                        fontWeight: FontWeight.w300,
                      ),
                    ),
                  if (typing && shown.isEmpty) const TextSpan(text: ' '),
                ],
              ),
              maxLines: widget.maxLines,
              overflow: widget.overflow,
              style: widget.style,
            );
          },
        ),
      ),
    );
  }
}

Widget subtitleText(
  String text,
  String Function(DateTime now)? line,
  TextStyle style,
) => line == null
    ? Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)
    : QuarterBuilder(
        builder: (context, now) => TypingText(
          line(now),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      );
