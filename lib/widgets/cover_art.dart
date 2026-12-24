import 'package:flutter/material.dart';

import '../services/covers/cover_store.dart';

class CoverArt extends StatelessWidget {
  const CoverArt({
    super.key,
    required this.coverKey,
    required this.size,
    this.radius = 12,
    this.circle = false,
    this.pixels,
    this.smooth = false,
    this.step = 1,
    this.under,
  });

  final String coverKey;
  final double size;
  final double radius;

  final bool circle;
  final int? pixels;
  final bool smooth;
  final int step;
  final Widget? under;

  static int decodeWidth(double pixels, int step) =>
      (pixels / step).ceil() * step;

  static ImageProvider? imageOf(
    BuildContext context,
    String coverKey,
    double size,
  ) {
    final file = CoverStore.fileFor(coverKey);
    if (file == null) return null;
    final wanted = size * MediaQuery.devicePixelRatioOf(context);
    return ResizeImage(FileImage(file), width: wanted.round());
  }

  @override
  Widget build(BuildContext context) {
    final file = CoverStore.fileFor(coverKey);
    final blocks = pixels;
    final wanted = size * MediaQuery.devicePixelRatioOf(context);
    final px =
        blocks ?? (step > 1 ? decodeWidth(wanted, step) : wanted.round());
    final placeholder = _Placeholder(size: size);
    final under = this.under;

    final Widget image = file == null
        ? placeholder
        : Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: px,
            gaplessPlayback: true,
            filterQuality: blocks == null || smooth
                ? FilterQuality.medium
                : FilterQuality.none,
            frameBuilder: under == null
                ? null
                : (_, image, frame, ready) => ready || frame != null
                      ? image
                      : Stack(fit: StackFit.expand, children: [under, image]),
            errorBuilder: (_, _, _) => placeholder,
          );

    return SizedBox.square(
      dimension: size,
      child: circle
          ? ClipOval(child: image)
          : ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: image,
            ),
    );
  }
}

class FramedCover extends StatelessWidget {
  const FramedCover({super.key, required this.cover});

  static const radius = 18.0;

  final CoverArt cover;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Colors.white24),
    ),
    child: cover,
  );
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      color: Colors.white.withValues(alpha: 0.05),
      child: Icon(
        Icons.music_note_rounded,
        color: Colors.white54,
        size: size * 0.45,
      ),
    );
  }
}
