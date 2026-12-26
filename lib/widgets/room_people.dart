import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/motion.dart';
import '../app/scroll_behavior.dart';
import '../l10n/l10n.dart';
import '../services/room/state.dart';
import 'cover_art.dart';
import 'faded_edges.dart';
import 'tips.dart';

class RoomSeat extends StatelessWidget {
  const RoomSeat(
    this.name, {
    super.key,
    this.size = 40,
    this.rim = false,
    this.away = false,
  });

  final String name;
  final double size;
  final bool rim;
  final bool away;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: RoomTags.change,
    opacity: away ? 0.4 : 1,
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: rim ? const Color(0xFF4A4A4A) : const Color(0x33FFFFFF),
        border: rim
            ? Border.all(color: const Color(0xFF1A1A1A), width: 2)
            : Border.all(color: Colors.white24),
      ),
      child: ExcludeSemantics(
        child: MediaQuery.withNoTextScaling(
          child: Text(
            RoomMember.initialOf(name),
            style: TextStyle(
              color: Colors.white,
              fontFamily: 'Inter',
              fontSize: size * 0.4,
              height: 1,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    ),
  );
}

class SeatRow extends StatelessWidget {
  const SeatRow({super.key, required this.initials, this.size = 34});

  static const most = 5;

  final List<String> initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    final step = size * 0.7;
    final shown = initials.take(most).toList();
    return SizedBox(
      width: size + (math.max(1, shown.length) - 1) * step,
      height: size,
      child: Stack(
        children: [
          for (final (i, letter) in shown.indexed)
            Positioned(
              left: i * step,
              child: RoomSeat(letter, size: size, rim: true),
            ),
        ],
      ),
    );
  }
}

class RoomNames extends StatelessWidget {
  const RoomNames({
    super.key,
    required this.people,
    required this.me,
    this.owner,
  });

  static const tabletFrom = 600.0;

  static bool on(BuildContext context) =>
      Tip.onTouch && MediaQuery.sizeOf(context).shortestSide < tabletFrom;

  final List<RoomMember> people;
  final String me;
  final String? owner;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        for (final (i, member) in people.indexed) ...[
          if (i > 0) const TextSpan(text: ', '),
          TextSpan(
            text: member.id == me ? context.l.roomYou : member.name,
            style: TextStyle(
              color: member.away
                  ? Colors.white38
                  : member.id == owner
                  ? Colors.white
                  : null,
              fontWeight: member.id == owner ? FontWeight.w700 : null,
            ),
          ),
        ],
      ],
    ),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(
      color: Colors.white70,
      fontFamily: 'Inter',
      fontSize: 14,
    ),
  );
}

class RoomTags extends StatefulWidget {
  const RoomTags({
    super.key,
    required this.people,
    required this.me,
    required this.onTap,
    this.owner,
    this.side = fade,
    this.centered = false,
  });

  static const height = 36.0;
  static const gap = 8.0;
  static const fade = 14.0;
  static const change = Duration(milliseconds: 320);

  final List<RoomMember> people;
  final String me;
  final String? owner;
  final double side;
  final bool centered;
  final VoidCallback onTap;

  @override
  State<RoomTags> createState() => _RoomTagsState();
}

class _Tag {
  _Tag(this.member, this.grown)
    : size = CurvedAnimation(
        parent: grown,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );

  final key = GlobalKey();
  final AnimationController grown;
  final CurvedAnimation size;
  RoomMember member;
  bool leaving = false;

  void dispose() {
    size.dispose();
    grown.dispose();
  }
}

class _RoomTagsState extends State<RoomTags> with TickerProviderStateMixin {
  final _tags = <_Tag>[];

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    _tags.addAll([for (final member in widget.people) _tagOf(member, 1)]);
    _show();
  }

  _Tag _tagOf(RoomMember member, double grown) => _Tag(
    member,
    AnimationController(
      vsync: this,
      duration: RoomTags.change,
      reverseDuration: const Duration(milliseconds: 220),
      value: grown,
    ),
  );

  @override
  void didUpdateWidget(RoomTags old) {
    super.didUpdateWidget(old);
    final still = _still;
    final here = {for (final member in widget.people) member.id: member};
    for (final tag in _tags.toList()) {
      final member = here.remove(tag.member.id);
      if (member != null) {
        tag.member = member;
        if (tag.leaving) unawaited(tag.grown.forward());
        tag.leaving = false;
      } else if (still) {
        _remove(tag);
      } else if (!tag.leaving) {
        tag.leaving = true;
        tag.grown.reverse().whenComplete(() {
          if (mounted) setState(() => _remove(tag));
        });
      }
    }
    for (final member in here.values) {
      final tag = _tagOf(member, still ? 1 : 0);
      _tags.add(tag);
      if (!still) unawaited(tag.grown.forward());
    }
    if (widget.owner != old.owner) _show();
  }

  void _remove(_Tag tag) {
    if (!_tags.remove(tag)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => tag.dispose());
  }

  void _show() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final tag in _tags) {
        final place = tag.key.currentContext;
        if (tag.member.id != widget.owner || place == null) continue;
        unawaited(
          Scrollable.ensureVisible(
            place,
            alignment: 0.5,
            duration: _still ? Duration.zero : RoomTags.change,
            curve: Curves.easeOutCubic,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    for (final tag in _tags) {
      tag.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const half = RoomTags.gap / 2;
    final edge = widget.side - half;
    return SizedBox(
      height: RoomTags.height,
      child: LayoutBuilder(
        builder: (context, c) => FadedEdges(
          start: RoomTags.fade,
          end: RoomTags.fade,
          child: DragScroll(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: edge),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: math.max(0, c.maxWidth - edge * 2),
                ),
                child: Row(
                  mainAxisAlignment: widget.centered
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    for (final tag in _tags)
                      SizeTransition(
                        key: tag.key,
                        sizeFactor: tag.size,
                        axis: Axis.horizontal,
                        child: FadeTransition(
                          opacity: tag.size,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: half,
                            ),
                            child: _NameTag(
                              name: tag.member.id == widget.me
                                  ? context.l.roomYou
                                  : tag.member.name,
                              lit: tag.member.id == widget.owner,
                              away: tag.member.away,
                              still: _still,
                              onTap: widget.onTap,
                              onSettled: _show,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NameTag extends StatelessWidget {
  const _NameTag({
    required this.name,
    required this.lit,
    required this.away,
    required this.still,
    required this.onTap,
    required this.onSettled,
  });

  static const _longest = 160.0;
  static const _shape = StadiumBorder();
  static const _curve = Curves.easeOutCubic;

  final String name;
  final bool lit;
  final bool away;
  final bool still;
  final VoidCallback onTap;
  final VoidCallback onSettled;

  @override
  Widget build(BuildContext context) {
    final change = still ? Duration.zero : RoomTags.change;
    return Semantics(
      button: true,
      selected: lit,
      child: AnimatedOpacity(
        duration: change,
        opacity: away ? 0.4 : 1,
        child: AnimatedContainer(
          duration: change,
          curve: _curve,
          height: RoomTags.height,
          decoration: ShapeDecoration(
            shape: _shape,
            color: lit ? Colors.white : Colors.white.withValues(alpha: 0.12),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: _shape,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRect(
                      child: AnimatedAlign(
                        duration: change,
                        curve: _curve,
                        alignment: Alignment.centerRight,
                        widthFactor: lit ? 1 : 0,
                        onEnd: lit ? onSettled : null,
                        child: const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.graphic_eq_rounded,
                            color: Colors.black,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: _longest),
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.4,
                        child: AnimatedDefaultTextStyle(
                          duration: change,
                          curve: _curve,
                          style: TextStyle(
                            color: lit ? Colors.black : Colors.white,
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: lit ? FontWeight.w700 : FontWeight.w500,
                          ),
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RoomCover extends StatelessWidget {
  const RoomCover({super.key, required this.side, this.coverKey, this.onTap});

  final double side;
  final String? coverKey;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final key = coverKey;
    return SizedBox.square(
      dimension: side,
      child: AnimatedSwitcher(
        transitionBuilder: fadeSwitch,
        duration: const Duration(milliseconds: 360),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        child: key == null
            ? _EmptyPlate(key: const ValueKey('empty'), side: side)
            : Semantics(
                key: ValueKey(key),
                button: true,
                label: context.l.openPlayer,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onTap,
                    child: FramedCover(
                      cover: CoverArt(
                        coverKey: key,
                        size: side,
                        radius: FramedCover.radius,
                        step: 64,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _EmptyPlate extends StatelessWidget {
  const _EmptyPlate({super.key, required this.side});

  final double side;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final pad = side < 240 ? 14.0 : 24.0;
    return Container(
      width: side,
      height: side,
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(FramedCover.radius),
        border: Border.all(color: Colors.white24),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: side - pad * 2 - 2,
          child: Column(
            children: [
              Icon(
                Icons.music_note_rounded,
                color: Colors.white54,
                size: side < 240 ? 32 : 44,
              ),
              const SizedBox(height: 12),
              Text(
                l.roomEmptyTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'Inter',
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l.roomEmptyBody,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  fontFamily: 'Inter',
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
