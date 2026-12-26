import 'dart:ui';

import 'particles/particle_preset.dart';

enum EggNeed { syncedLyrics }

enum StickerPlace { cover, edges }

enum LyricMotion {
  lift,
  wave,
  bounce,
  float,
  jelly,
  slam,
  flicker,
  gust,
  swing,
  step,
  sink,
  recall,
  still,
  magnet,
}

enum LightShape { spotlight, screen }

enum MomentKind { shake, flash, tint, ambient, letterbox }

enum FrameStyle { polaroid, postcard, gothic, gilded }

sealed class EggPiece {
  const EggPiece();

  Set<EggNeed> get needs => const {};
}

class ParticlePiece extends EggPiece {
  const ParticlePiece(
    this.preset, {
    this.colors,
    this.count,
    this.speed = 1,
    this.size = 1,
    this.shape,
    this.group = 0,
  });

  final ParticlePreset preset;
  final List<Color>? colors;
  final int? count;
  final double speed;
  final double size;
  final ParticleShape? shape;
  final int group;
}

class WavesPiece extends EggPiece {
  const WavesPiece({
    this.colors = const [
      Color(0xFF2E6F95),
      Color(0xFF3FA7D6),
      Color(0xFF7FD3E8),
    ],
    this.height = 0.14,
    this.speed = 1,
  });

  final List<Color> colors;
  final double height;
  final double speed;
}

class NightSkyPiece extends EggPiece {
  const NightSkyPiece({
    this.stars = 36,
    this.shootingStars = true,
    this.tint = const Color(0xFF0B1A3A),
    this.colors = const [
      Color(0xFFFFFFFF),
      Color(0xFFFFF4D6),
      Color(0xFFDDE8FF),
    ],
  });

  final int stars;
  final bool shootingStars;
  final Color? tint;
  final List<Color> colors;
}

class GrainPiece extends EggPiece {
  const GrainPiece({
    this.amount = 0.5,
    this.tint = const Color(0xFFFFB466),
    this.vignette = true,
  });

  final double amount;
  final Color? tint;
  final bool vignette;
}

class StickerPiece extends EggPiece {
  const StickerPiece(
    this.shape, {
    this.place = StickerPlace.cover,
    this.colors = const [
      Color(0xFFFF8FAB),
      Color(0xFFFFD166),
      Color(0xFF9BDEFF),
      Color(0xFFC3A6FF),
    ],
    this.count = 4,
    this.size = 1,
    this.shapes = const [],
  });

  final ParticleShape shape;
  final StickerPlace place;
  final List<Color> colors;
  final int count;
  final double size;
  final List<ParticleShape> shapes;

  ParticleShape shapeAt(int index) =>
      shapes.isEmpty ? shape : shapes[index % shapes.length];
}

class PulsePiece extends EggPiece {
  const PulsePiece({
    this.bpm = 72,
    this.fastBpm = 140,
    this.fast = const [],
    this.skips = const [],
    this.flats = const [],
    this.until,
    this.color = const Color(0xFFA6E0D0),
    this.alarm = const Color(0xFFFF4FA0),
  });

  final double bpm;
  final double fastBpm;
  final List<(Duration, Duration)> fast;
  final List<(Duration, Duration)> skips;
  final List<(Duration, Duration)> flats;
  final Duration? until;
  final Color color;
  final Color alarm;
}

class MonitorPiece extends EggPiece {
  const MonitorPiece({
    this.bezel = const Color(0xFFA6E0D0),
    this.panel = const Color(0xFF14211E),
    this.text = const Color(0xFFA6E0D0),
    this.alarm = const Color(0xFFFF4FA0),
  });

  final Color bezel;
  final Color panel;
  final Color text;
  final Color alarm;
}

class CracksPiece extends EggPiece {
  const CracksPiece(
    this.times, {
    this.color = const Color(0xFFE6E8EC),
    this.opacity = 0.55,
    this.edges = false,
    this.scar = 1,
    this.fade = const Duration(milliseconds: 2500),
  });

  final List<Duration> times;
  final Color color;
  final double opacity;
  final bool edges;
  final double scar;
  final Duration fade;
}

class FramePiece extends EggPiece {
  const FramePiece({
    this.style = FrameStyle.polaroid,
    this.paper = const Color(0xFFF2EFE8),
    this.ink = const Color(0xFF3A3A3A),
    this.accent = const Color(0xFFB3152F),
    this.mono = false,
    this.develop,
  });

  final FrameStyle style;
  final Color paper;
  final Color ink;
  final Color accent;
  final bool mono;
  final int? develop;
}

class FavoritePiece extends EggPiece {
  const FavoritePiece({
    this.shape = ParticleShape.rose,
    this.color = const Color(0xFF6F9BFF),
    this.outline = const Color(0xFFFFFFFF),
  });

  final ParticleShape shape;
  final Color color;
  final Color outline;
}

class ThumbPiece extends EggPiece {
  const ThumbPiece({
    this.shape = ParticleShape.rose,
    this.color = const Color(0xFF6F9BFF),
    this.outline = const Color(0xFFFFFFFF),
    this.size = 10,
  });

  final ParticleShape shape;
  final Color color;
  final Color outline;
  final double size;
}

class PhotosPiece extends EggPiece {
  const PhotosPiece({
    required this.slot,
    this.from = Duration.zero,
    this.until,
    this.hanging = true,
    this.falling = 5,
    this.mono = true,
    this.paper = const Color(0xFFF3F0EA),
    this.string = const Color(0xFFE8E4DC),
  });

  final String slot;
  final Duration from;
  final Duration? until;
  final bool hanging;
  final int falling;
  final bool mono;
  final Color paper;
  final Color string;
}

class FilmPiece extends EggPiece {
  const FilmPiece({
    this.scratches = 1,
    this.dust = 1,
    this.flicker = 1,
    this.color = const Color(0xFFFFFFFF),
  });

  final double scratches;
  final double dust;
  final double flicker;
  final Color color;
}

class RetroPiece extends EggPiece {
  const RetroPiece({
    this.font,
    this.titleFont,
    this.titleScale = 1,
    this.pixels,
    this.smooth = false,
    this.scanlines = 0.5,
    this.minSize = 0,
  });

  final String? font;
  final String? titleFont;
  final double titleScale;
  final int? pixels;
  final bool smooth;
  final double scanlines;
  final double minSize;
}

class CurtainPiece extends EggPiece {
  const CurtainPiece({
    this.peeks = const [],
    this.close,
    this.closeLength = const Duration(seconds: 20),
    this.peek = 0.24,
    this.color = const Color(0xFFE08A4F),
    this.shade = const Color(0xFF7A3A1C),
    this.trim = const Color(0xFFFFD9A8),
  });

  final List<(Duration, Duration)> peeks;
  final Duration? close;
  final Duration closeLength;
  final double peek;
  final Color color;
  final Color shade;
  final Color trim;
}

class SmokePiece extends EggPiece {
  const SmokePiece({
    this.color = const Color(0xFFD8D8DA),
    this.count = 9,
    this.opacity = 0.22,
    this.height = 0.6,
    this.speed = 1,
    this.size = 1,
    this.group = 0,
  });

  final Color color;
  final int count;
  final double opacity;
  final double height;
  final double speed;
  final double size;
  final int group;
}

class CamcorderPiece extends EggPiece {
  const CamcorderPiece({
    this.label = 'REC',
    this.date = '',
    this.color = const Color(0xFFF4F1EC),
    this.dot = const Color(0xFFE5483B),
    this.opacity = 0.8,
  });

  final String label;
  final String date;
  final Color color;
  final Color dot;
  final double opacity;
}

class PhoneLine {
  const PhoneLine(this.at, this.text, {this.mine = false});

  final Duration at;
  final String text;
  final bool mine;
}

class PhoneCallPiece extends EggPiece {
  const PhoneCallPiece({
    required this.ring,
    required this.answer,
    required this.end,
    required this.number,
    this.lines = const [],
    this.ended = 'Call ended',
    this.save = 'Save number?',
    this.saveAt,
    this.body = const Color(0xFF2B2D31),
    this.screen = const Color(0xFF0E1116),
    this.text = const Color(0xFFF2F4F7),
    this.accent = const Color(0xFF8CC8F2),
    this.accept = const Color(0xFF4CB06C),
    this.decline = const Color(0xFFE0574F),
    this.bubble = const Color(0xFF2E3640),
  });

  final Duration ring;
  final Duration answer;
  final Duration end;
  final String number;
  final List<PhoneLine> lines;
  final String ended;
  final String save;
  final Duration? saveAt;
  final Color body;
  final Color screen;
  final Color text;
  final Color accent;
  final Color accept;
  final Color decline;
  final Color bubble;
}

class CheckerPiece extends EggPiece {
  const CheckerPiece({
    this.colors = const [Color(0xFFFFC8E6), Color(0xFFFFFFFF)],
    this.height = 0.24,
    this.opacity = 0.35,
    this.speed = 1,
  });

  final List<Color> colors;
  final double height;
  final double opacity;
  final double speed;
}

class ThemePiece extends EggPiece {
  const ThemePiece({
    required this.top,
    required this.bottom,
    required this.accent,
    this.strength = 0.5,
  });

  final Color top;
  final Color bottom;
  final Color accent;
  final double strength;
}

class AppTintPiece extends EggPiece {
  const AppTintPiece({required this.dark, required this.light, this.fade});

  final Color dark;
  final Color light;
  final Duration? fade;
}

class LightPiece extends EggPiece {
  const LightPiece({
    this.shape = LightShape.spotlight,
    this.color = const Color(0xFF7FE6D6),
    this.darkness = 0.5,
    this.sway = 1,
    this.flicker = 0.2,
    this.motes = 0,
    this.moteColors = const [],
    this.moteShape,
  });

  final LightShape shape;
  final Color color;
  final double darkness;
  final double sway;
  final double flicker;
  final int motes;
  final List<Color> moteColors;
  final ParticleShape? moteShape;
}

class GlassPiece extends EggPiece {
  const GlassPiece({this.color = const Color(0xFFBFD8FF), this.strength = 1});

  final Color color;
  final double strength;
}

class CoverGlowPiece extends EggPiece {
  const CoverGlowPiece({
    this.color = const Color(0xFF9DBEFF),
    this.strength = 0.55,
    this.flicker = 0.3,
  });

  final Color color;
  final double strength;
  final double flicker;
}

class DripsPiece extends EggPiece {
  const DripsPiece({
    this.count = 6,
    this.colors = const [Color(0xFF5A0414), Color(0xFFE0325A)],
  });

  final int count;
  final List<Color> colors;
}

class EggMoment {
  const EggMoment.shake(this.at, {this.strength = 1, this.length = shakeTime})
    : kind = MomentKind.shake,
      color = null,
      tint = null,
      group = 0;

  const EggMoment.flash(this.at, Color this.color, {this.length = flashTime})
    : kind = MomentKind.flash,
      strength = 1,
      tint = null,
      group = 0;

  const EggMoment.tint(this.at, AppTintPiece this.tint)
    : kind = MomentKind.tint,
      strength = 1,
      color = null,
      length = Duration.zero,
      group = 0;

  const EggMoment.ambient(
    this.at,
    double level, {
    Duration fade = ambientFade,
    this.group = 0,
  }) : kind = MomentKind.ambient,
       strength = level,
       length = fade,
       color = null,
       tint = null;

  const EggMoment.letterbox(this.at, {this.length = letterboxTime})
    : kind = MomentKind.letterbox,
      strength = 1,
      color = null,
      tint = null,
      group = 0;

  static const letterboxTime = Duration(seconds: 4);
  static const shakeTime = Duration(milliseconds: 450);
  static const flashTime = Duration(milliseconds: 600);
  static const ambientFade = Duration(seconds: 3);

  final Duration at;
  final MomentKind kind;
  final double strength;
  final Duration length;
  final Color? color;
  final AppTintPiece? tint;
  final int group;
}

class SnowHeartStory {
  const SnowHeartStory({
    required this.gives,
    this.breaks = const [],
    this.mends = const [],
    this.hot = const [],
    this.frozen = const [],
    this.flight = const Duration(milliseconds: 2240),
    this.color = const Color(0xFFD9222C),
    this.faded = const Color(0xFF6B4548),
    this.ice = const Color(0xFFCBD9E6),
  });

  final List<Duration> gives;
  final List<Duration> breaks;
  final List<Duration> mends;
  final List<(Duration, Duration)> hot;
  final List<(Duration, Duration)> frozen;
  final Duration flight;
  final Color color;
  final Color faded;
  final Color ice;
}

class SnowPiece extends EggPiece {
  const SnowPiece({
    this.flakes = 60,
    this.speed = 1,
    this.depth = 14,
    this.bpm = 120,
    this.color = const Color(0xFFF6F7F9),
    this.shade = const Color(0xFFBFC8D6),
    this.accent = const Color(0xFFC8161D),
    this.ink = const Color(0xFF1B1B1E),
    this.cloth,
    this.paces = const [],
    this.knocks = const [],
    this.heart,
  });

  final int flakes;
  final double speed;
  final double depth;
  final double bpm;
  final Color color;
  final Color shade;
  final Color accent;
  final Color ink;
  final Color? cloth;
  final List<(Duration, Duration, double)> paces;
  final List<(Duration, double)> knocks;
  final SnowHeartStory? heart;
}

class GarlandPiece extends EggPiece {
  const GarlandPiece({
    required this.from,
    required this.until,
    this.bpm = 120,
    this.colors = const [Color(0xFFFFFFFF), Color(0xFFE02A2F)],
    this.wire = const Color(0x99FFFFFF),
  });

  final Duration from;
  final Duration until;
  final double bpm;
  final List<Color> colors;
  final Color wire;
}

class RosePiece extends EggPiece {
  const RosePiece({
    required this.snap,
    this.count = 1,
    this.bloom = const Duration(seconds: 6),
    this.fall = const Duration(seconds: 6),
    this.petal = const Color(0xFFC8161D),
    this.heart = const Color(0xFFE3241B),
    this.edge = const Color(0xFF7A0A10),
    this.stem = const Color(0xFF2E6B3A),
    this.withered = const Color(0xFF5B2A22),
  });

  final Duration snap;
  final int count;
  final Duration bloom;
  final Duration fall;
  final Color petal;
  final Color heart;
  final Color edge;
  final Color stem;
  final Color withered;
}

class MomentsPiece extends EggPiece {
  const MomentsPiece(this.moments);

  final List<EggMoment> moments;
}

class LyricGhost {
  const LyricGhost({
    this.marks = const {},
    this.calm = const {},
    this.harsh = const {},
    this.colors = const [Color(0xFFFF4D6D), Color(0xFF4DD8FF)],
    this.calmColor,
  });

  final Set<String> marks;
  final Set<String> calm;
  final Set<String> harsh;
  final List<Color> colors;
  final Color? calmColor;
}

class LyricChat {
  const LyricChat({
    required this.from,
    required this.to,
    this.replies = const {},
    this.left = const Color(0xFF3A3A3C),
    this.right = const Color(0xFF3D6BE0),
  });

  final Duration from;
  final Duration to;
  final Set<String> replies;
  final Color left;
  final Color right;
}

class LyricDuet {
  const LyricDuet({this.voice = 2, this.lit, this.dim, this.italic = true});

  final int voice;
  final Color? lit;
  final Color? dim;
  final bool italic;
}

class LyricSparks {
  const LyricSparks({
    this.shapes = const [ParticleShape.heart, ParticleShape.sparkle],
    this.colors = const [
      Color(0xFFFF8FB8),
      Color(0xFFFFC2D9),
      Color(0xFFD7BFFF),
    ],
    this.perWord = 2,
    this.keywords = const {},
    this.perKeyword = 7,
    this.perHype = 0,
    this.keywordShapes = const {},
    this.shapeColors = const {},
    this.edge = const Color(0xFFFFFFFF),
    this.size = 1,
  });

  final List<ParticleShape> shapes;
  final List<Color> colors;
  final int perWord;
  final Set<String> keywords;
  final int perKeyword;
  final int perHype;
  final Map<String, ParticleShape> keywordShapes;
  final Map<ParticleShape, List<Color>> shapeColors;
  final Color? edge;
  final double size;
}

class LyricStylePiece extends EggPiece {
  const LyricStylePiece({
    this.motion = LyricMotion.lift,
    this.lit,
    this.dim,
    this.weight,
    this.italic = false,
    this.spacing,
    this.fill,
    this.outline,
    this.shadow,
    this.sparks,
    this.gapShape,
    this.gapColors = const [],
    this.gapBubble,
    this.hot = const {},
    this.hotColor,
    this.ghost,
    this.tears = const {},
    this.tearColor,
    this.bright = const {},
    this.spin = const {},
    this.drop = const {},
    this.hype = const {},
    this.chat,
    this.neon = const {},
    this.neonColor,
    this.font,
    this.frames = 0,
    this.fade = const {},
    this.duet,
    this.smear,
    this.wholeLines = false,
    this.from = Duration.zero,
    this.until,
  });

  final LyricMotion motion;
  final Color? lit;
  final Color? dim;
  final FontWeight? weight;
  final bool italic;
  final double? spacing;
  final List<Color>? fill;
  final Color? outline;
  final Color? shadow;
  final LyricSparks? sparks;
  final ParticleShape? gapShape;
  final List<Color> gapColors;
  final Color? gapBubble;
  final Set<String> hot;
  final Color? hotColor;
  final LyricGhost? ghost;
  final Set<String> tears;
  final Color? tearColor;
  final Set<String> bright;
  final Set<String> spin;
  final Set<String> drop;
  final Set<String> hype;
  final LyricChat? chat;
  final Set<String> neon;
  final Color? neonColor;
  final String? font;
  final int frames;
  final Set<String> fade;
  final LyricDuet? duet;
  final Color? smear;
  final bool wholeLines;
  final Duration from;
  final Duration? until;

  bool covers(Duration at) => at >= from && (until == null || at < until!);

  @override
  Set<EggNeed> get needs => const {EggNeed.syncedLyrics};
}

class EggEntry {
  const EggEntry({
    required this.title,
    required this.artists,
    required this.durationsMs,
    required this.pieces,
    this.alsoTitled = const [],
    this.albums = const [],
    this.years = const [],
    this.tracks = const [],
    this.allow = const {},
  });

  final String title;
  final List<String> alsoTitled;
  final List<String> artists;
  final List<int> durationsMs;
  final List<String> albums;
  final List<int> years;
  final List<int> tracks;
  final Set<String> allow;
  final List<EggPiece> pieces;

  Set<EggNeed> get needs => {for (final p in pieces) ...p.needs};
}
