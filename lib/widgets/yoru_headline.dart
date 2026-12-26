import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/motion.dart';
import '../easter_eggs/ambient/snow_ledge.dart';
import '../app/layout.dart';
import '../cover_colors/cover_fluid.dart';
import '../cover_colors/cover_palette.dart';
import '../models/song.dart';
import '../providers/yoru_controller.dart';
import '../providers/yoru_messages_controller.dart';
import '../services/yoru_messages/message_writer.dart';
import 'cover_art.dart';
import '../l10n/l10n.dart';
import 'yoru_typing.dart';

class HeadlineLook {
  const HeadlineLook({
    required this.height,
    required this.pad,
    required this.gap,
    required this.cover,
    required this.quote,
    required this.plain,
    required this.rest,
    required this.above,
    required this.between,
    this.top = 8,
    this.corner = false,
  });

  static const cornerBelow = 560.0;
  static const beside = 0.37;
  static const roomyText = 120.0;
  static const usualWidth = 312.0;
  static const bigText = 1.35;

  static HeadlineLook of(AppLayout layout, double width, double scale) =>
      switch (layout) {
        AppLayout.desktop => HeadlineLook(
          height: 220,
          pad: 24,
          gap: 20,
          cover: math.min(172, width * beside),
          quote: 26,
          plain: 22,
          rest: 15,
          above: 10,
          between: 8,
        ),
        AppLayout.phone when width < cornerBelow => _corner(width, scale),
        AppLayout.phone => HeadlineLook(
          height: 176 + _extra(scale),
          pad: 22,
          gap: 22,
          cover: 132,
          quote: 24,
          plain: 21,
          rest: 14,
          above: 8,
          between: 6,
          top: 16,
        ),
        AppLayout.mini => HeadlineLook(
          height: 128 + _extra(scale),
          pad: 16,
          gap: 18,
          cover: 96,
          quote: 21,
          plain: 19,
          rest: 13,
          above: 5,
          between: 5,
          top: 6,
        ),
      };

  static double _extra(double scale) => math.max(0, scale - 1.2) * 56;

  static HeadlineLook _corner(double width, double scale) {
    const pad = 18.0, gap = 10.0, between = 5.0, quote = 20.0, rest = 13.0;
    final cover = (width * 0.2).clamp(60.0, 76.0);
    final lines = scale * usualWidth / width > bigText ? 3 : 2;
    final words =
        lines * (YoruHeadline.bigLine * quote + YoruHeadline.restLine * rest);
    return HeadlineLook(
      height: 2 * pad + cover + gap + between + words * scale,
      pad: pad,
      gap: gap,
      cover: cover,
      quote: quote,
      plain: quote,
      rest: rest,
      above: 5,
      between: between,
      top: 16,
      corner: true,
    );
  }

  final double height;
  final double pad;
  final double gap;
  final double cover;
  final double quote;
  final double plain;
  final double rest;
  final double above;
  final double between;
  final double top;
  final bool corner;

  bool showsCover(double width, double scale) =>
      corner || width - 2 * pad - gap - cover >= roomyText * scale;

  Size room(double width, double label, {required bool cover}) {
    final w = width - 2 * pad;
    final h = height - 2 * pad;
    if (!cover) return Size(w, h - label);
    return corner
        ? Size(w, h - this.cover - gap)
        : Size(w - this.cover - gap, h - label);
  }
}

typedef HeadlineFit = ({double size, int lines, String rest, int restLines});
typedef TextSpread = ({double height, int lines, double width, bool whole});

class YoruHeadline extends StatefulWidget {
  const YoruHeadline({super.key});

  static const least = 14.0;
  static const mostLines = 4;
  static const bigLine = 1.15;
  static const restLine = 1.25;
  static const caretRoom = 6.0;
  static const fewerLines = 0.84;
  static const change = Duration(milliseconds: 900);

  static const labelStyle = TextStyle(
    color: Colors.white70,
    fontFamily: 'Inter',
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.6,
  );

  static TextStyle bigStyle(double size) => TextStyle(
    color: Colors.white,
    fontFamily: 'Inter',
    fontSize: size,
    fontWeight: FontWeight.w800,
    height: bigLine,
  );

  static TextStyle restStyle(double size) => TextStyle(
    color: Colors.white70,
    fontFamily: 'Inter',
    fontSize: size,
    fontWeight: FontWeight.w600,
    height: restLine,
  );

  static final _firstEnd = RegExp(r'[.?!\u3002\uFF01\uFF1F]+\s*');

  static String invitation(String rest) {
    final end = _firstEnd.firstMatch(rest)?.end ?? rest.length;
    return end < rest.length ? rest.substring(end) : rest;
  }

  static TextSpread measure(
    BuildContext context,
    String text,
    TextStyle style,
    double width, {
    bool even = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    int lines() => painter.computeLineMetrics().length;
    final count = lines();
    final height = painter.height;
    final whole = painter.minIntrinsicWidth <= width + 0.5;
    var wide = width;
    if (even && count > 1) {
      var narrow = math.min(painter.minIntrinsicWidth, width);
      while (wide - narrow > 1) {
        final middle = (wide + narrow) / 2;
        painter.layout(maxWidth: middle);
        if (lines() > count) {
          narrow = middle;
        } else {
          wide = middle;
        }
      }
    }
    painter.dispose();
    return (height: height, lines: count, width: wide, whole: whole);
  }

  static HeadlineFit fit(
    BuildContext context, {
    required String? quote,
    required String rest,
    required HeadlineLook look,
    required Size room,
  }) {
    final big = quote ?? rest;
    final most = quote == null ? look.plain : look.quote;
    for (final said in quote == null ? [''] : {rest, invitation(rest)}) {
      final small = quote == null
          ? null
          : measure(context, said, restStyle(look.rest), room.width);
      final left =
          room.height - (small == null ? 0 : small.height + look.between);
      HeadlineFit? found;
      for (var size = most; size >= least; size--) {
        if (found != null && size < found.size * fewerLines) break;
        final m = measure(context, big, bigStyle(size), room.width);
        if (!m.whole || m.height > left) continue;
        if (m.lines > (found == null ? mostLines : found.lines - 1)) continue;
        final better = (
          size: size,
          lines: m.lines,
          rest: said,
          restLines: small?.lines ?? 0,
        );
        if (found != null || !look.corner) return better;
        found = better;
      }
      if (found != null) return found;
    }
    final line = measure(context, 'A', bigStyle(least), room.width).height;
    final last = quote == null
        ? 0.0
        : measure(context, 'A', restStyle(look.rest), room.width).height +
              look.between;
    return (
      size: least,
      lines: math.max(1, ((room.height - last) / line).floor()),
      rest: quote == null ? '' : invitation(rest),
      restLines: quote == null ? 0 : 1,
    );
  }

  static ({String? quote, String rest}) split(String body) {
    final m = RegExp(r'^"([^"]+?)(\.\.\.)?"\s*(.*)$').firstMatch(body);
    if (m == null) return (quote: null, rest: body);
    return (quote: '${m[1]}${m[2] ?? ''}', rest: m[3] ?? '');
  }

  @override
  State<YoruHeadline> createState() => _YoruHeadlineState();
}

class _YoruHeadlineState extends State<YoruHeadline> {
  YoruMessage? _message;
  Song? _song;
  CoverPalette _palette = CoverPalette.fallback;
  String? _language;
  Timer? _timer;
  GlobalKey _words = GlobalKey();
  (String?, bool)? _shape;

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(QuarterBuilder.untilNext(DateTime.now()), () {
      if (!mounted) return;
      _load();
      _schedule();
    });
  }

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  YoruMessagesController? get _messages {
    try {
      return context.read<YoruMessagesController>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = context.l.localeName;
    if (language == _language) return;
    _language = language;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    final messages = _messages;
    if (messages == null) return;
    final message = await messages.headline();
    if (!mounted) return;
    final song = messages.songOf(message.payload);
    final shape = (
      song?.coverKey,
      YoruHeadline.split(message.body).quote == null,
    );
    setState(() {
      if (shape != _shape) _words = GlobalKey();
      _shape = shape;
      _message = message;
      _song = song;
      _palette =
          (song == null ? null : CoverPalette.cached(song.coverKey)) ??
          CoverPalette.fallback;
    });
    if (song == null || !song.hasCover) return;
    final palette = await CoverPalette.load(song.coverKey);
    if (mounted) setState(() => _palette = palette);
  }

  @override
  Widget build(BuildContext context) {
    final on = context.select<YoruController, bool>((y) => y.enabled);
    final message = _message;
    if (!on || message == null) return const SizedBox.shrink();
    final text = YoruHeadline.split(message.body);
    final song = _song;
    final quote = text.quote;
    return LayoutBuilder(
      builder: (context, c) =>
          _card(context, message, text, song, quote, c.maxWidth - 48),
    );
  }

  Widget _card(
    BuildContext context,
    YoruMessage message,
    ({String? quote, String rest}) text,
    Song? song,
    String? quote,
    double width,
  ) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final look = HeadlineLook.of(AppLayout.on(context), width, scale);
    final covered =
        song != null && song.hasCover && look.showsCover(width, scale);
    final cover = covered
        ? CoverArt(
            coverKey: song.coverKey,
            size: look.cover,
            radius: look.corner ? 12 : 14,
          )
        : null;
    final words = Builder(
      builder: (context) => _wording(
        context,
        look: look,
        width: width,
        covered: covered,
        quote: quote == null ? null : '"$quote"',
        rest: text.rest,
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(24, look.top, 24, 8),
      child: SnowLedge(
        radius: 20,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: look.height,
            child: CoverFluid(
              palette: _palette,
              quiet: _words,
              child: AnimatedSwitcher(
                transitionBuilder: fadeSwitch,
                duration: YoruHeadline.change,
                child: Material(
                  key: ValueKey(_words),
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: message.payload.isEmpty
                        ? null
                        : () => _messages?.open(message.payload),
                    child: Padding(
                      padding: EdgeInsets.all(look.pad),
                      child: look.corner
                          ? Stack(
                              children: [
                                if (cover != null)
                                  Align(
                                    alignment: Alignment.topRight,
                                    child: cover,
                                  ),
                                Align(
                                  alignment: Alignment.bottomLeft,
                                  child: words,
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: words,
                                  ),
                                ),
                                if (cover != null) ...[
                                  SizedBox(width: look.gap),
                                  cover,
                                ],
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _wording(
    BuildContext context, {
    required HeadlineLook look,
    required double width,
    required bool covered,
    required String? quote,
    required String rest,
  }) {
    final label = YoruHeadline.measure(
      context,
      'YORU',
      YoruHeadline.labelStyle,
      width,
    ).height;
    final room = look.room(width, label + look.above, cover: covered);
    final fit = YoruHeadline.fit(
      context,
      quote: quote,
      rest: rest,
      look: look,
      room: room,
    );
    Widget typed(String text, TextStyle style, int lines) {
      final spread = YoruHeadline.measure(
        context,
        text,
        style,
        room.width,
        even: true,
      );
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: spread.lines > lines
              ? room.width
              : math.min(room.width, spread.width + YoruHeadline.caretRoom),
        ),
        child: TypingText(
          text,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      );
    }

    return Column(
      key: _words,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('YORU', style: YoruHeadline.labelStyle),
        SizedBox(height: look.above),
        typed(quote ?? rest, YoruHeadline.bigStyle(fit.size), fit.lines),
        if (quote != null) ...[
          SizedBox(height: look.between),
          typed(fit.rest, YoruHeadline.restStyle(look.rest), fit.restLines),
        ],
      ],
    );
  }
}
