import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/layout.dart';
import 'context_menu.dart';
import 'cover_art.dart';
import 'cover_flight.dart';
import '../l10n/l10n.dart';
import 'rounded_ink.dart';
import 'faded_edges.dart';
import 'tips.dart';

class CollectionCard extends StatelessWidget {
  const CollectionCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.size,
    this.coverKey = '',
    this.circle = false,
    this.centered = false,
    this.onTap,
  });

  static const textHeight = 50.0;

  final String title;
  final String subtitle;
  final double size;
  final String coverKey;
  final bool circle;
  final bool centered;
  final ValueChanged<CoverFlight>? onTap;

  @override
  Widget build(BuildContext context) {
    final align = centered ? TextAlign.center : TextAlign.start;
    final open = onTap;
    return CoverTakeoff(
      cover: CoverArt(
        coverKey: coverKey,
        size: size,
        radius: 14,
        circle: circle,
      ),
      builder: (context, flight, cover) => GestureDetector(
        onTap: open == null ? null : () => open(flight),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: size,
          child: Column(
            crossAxisAlignment: centered
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              cover,
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: align,
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: align,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontFamily: 'Inter',
                    fontSize: 12,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class NewCollectionCard extends StatelessWidget {
  const NewCollectionCard({
    super.key,
    required this.label,
    required this.size,
    required this.onTap,
  });

  final String label;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: const DashedFramePainter(),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.add_circle_outline_rounded,
                  color: Colors.white54,
                  size: 22,
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontFamily: 'Inter',
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DashedFramePainter extends CustomPainter {
  const DashedFramePainter({this.radius = 14, this.dash = 6, this.gap = 5});

  final double radius;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final frame = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.6),
          Radius.circular(radius),
        ),
      );
    for (final metric in frame.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + dash, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(DashedFramePainter old) =>
      old.radius != radius || old.dash != dash || old.gap != gap;
}

class CardGrid {
  CardGrid._();

  static const gap = 18.0;
  static const runGap = 20.0;
  static const target = 168.0;
  static const miniTarget = 112.0;

  static int columnsFor(double width, {double target = target}) =>
      ((width + gap) / (target + gap)).floor().clamp(2, 8);

  static double sizeFor(double width, int columns) =>
      (width - gap * (columns - 1)) / columns;
}

class ShelfHeading extends StatelessWidget {
  const ShelfHeading({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onMore,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    return RoomyInk(
      onTap: onMore,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icon, color: Colors.white, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontFamily: 'Inter',
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontFamily: 'Inter',
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            if (onMore != null)
              const Icon(Icons.chevron_right_rounded, color: Colors.white38),
          ],
        ),
      ),
    );
  }
}

class Shelf extends StatelessWidget {
  const Shelf({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.size = 140,
    this.extraHeight = CollectionCard.textHeight,
  });

  static const edge = 24.0;

  final int itemCount;
  final Widget Function(BuildContext context, int index, double size)
  itemBuilder;
  final double size;
  final double extraHeight;

  @override
  Widget build(BuildContext context) {
    final bleed = Tip.onTouch ? 0.0 : edge;
    return SizedBox(
      height: size + roomForText(context, extraHeight),
      child: LayoutBuilder(
        builder: (context, c) => OverflowBox(
          minWidth: c.maxWidth + bleed * 2,
          maxWidth: c.maxWidth + bleed * 2,
          child: ShelfScroll(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: EdgeInsets.symmetric(horizontal: bleed),
              itemCount: itemCount,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, i) => itemBuilder(context, i, size),
            ),
          ),
        ),
      ),
    );
  }
}

class SortChoice<T> {
  const SortChoice(this.value, this.label);

  final T value;
  final String label;
}

MenuAction sortAction<T>(
  BuildContext context, {
  required T value,
  required List<SortChoice<T>> choices,
  required ValueChanged<T> onChanged,
  required Offset anchor,
}) {
  final label = choices.firstWhere((c) => c.value == value).label;
  return MenuAction(
    context.l.sortBy(label),
    Icons.sort_rounded,
    () => WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      showContextMenu(context, anchor, [
        for (final c in choices)
          MenuAction(
            c.label,
            c.value == value ? Icons.check_rounded : Icons.sort_rounded,
            () => onChanged(c.value),
          ),
      ]);
    }),
  );
}
