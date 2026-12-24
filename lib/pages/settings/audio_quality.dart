import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../models/normalization.dart';
import '../../providers/equalizer_controller.dart';
import '../../providers/library_controller.dart';
import '../../providers/settings_controller.dart';
import '../../widgets/glass_popup.dart';
import '../../widgets/info_blocks.dart';
import '../../widgets/settings_scaffold.dart';
import 'equalizer.dart';
import '../../widgets/rounded_ink.dart';
import '../../l10n/l10n.dart';

class AudioQualityPage extends StatelessWidget {
  const AudioQualityPage({super.key});

  static String crossfadeLabel(int seconds, [AppLocalizations? words]) {
    final l = words ?? Language.english;
    return seconds == 0 ? l.off : l.crossfadeSeconds(seconds);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return SettingsScaffold(
      title: l.settingsAudioQuality,
      children: [
        const _CrossfadeTile(),
        const _EqualizerTile(),
        const _NormalizationTile(),
        const SizedBox(height: 16),
        InfoSection(l.gaplessTitle, l.gaplessBody),
        InfoSection(l.softPlayTitle, l.softPlayBody),
        InfoSection(l.promiseFilesTitle, l.audioFilesUntouchedBody),
      ],
    );
  }
}

class _CrossfadeTile extends StatefulWidget {
  const _CrossfadeTile();

  @override
  State<_CrossfadeTile> createState() => _CrossfadeTileState();
}

class _CrossfadeTileState extends State<_CrossfadeTile> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final value = _dragging ?? settings.crossfadeSeconds.toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.l.crossfade,
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              AudioQualityPage.crossfadeLabel(value.round(), context.l),
              style: const TextStyle(
                color: Colors.white70,
                fontFamily: 'Inter',
                fontSize: 14,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          context.l.crossfadeBody,
          style: const TextStyle(
            color: Colors.white54,
            fontFamily: 'Inter',
            fontSize: 13,
          ),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: Colors.white,
            inactiveTrackColor: Colors.white24,
            thumbColor: Colors.white,
            overlayColor: Colors.white12,
            activeTickMarkColor: Colors.black26,
            inactiveTickMarkColor: Colors.white24,
            valueIndicatorColor: Colors.white,
          ),
          child: Slider(
            value: value,
            max: SettingsController.maxCrossfade.toDouble(),
            divisions: SettingsController.maxCrossfade,
            semanticFormatterCallback: (v) =>
                AudioQualityPage.crossfadeLabel(v.round(), context.l),
            onChanged: (v) => setState(() => _dragging = v),
            onChangeEnd: (v) async {
              await settings.setCrossfadeSeconds(v.round());
              if (mounted) setState(() => _dragging = null);
            },
          ),
        ),
      ],
    );
  }
}

const _tileTitle = TextStyle(
  color: Colors.white,
  fontFamily: 'Inter',
  fontSize: 16,
  fontWeight: FontWeight.w600,
);
const _tileSubtitle = TextStyle(
  color: Colors.white54,
  fontFamily: 'Inter',
  fontSize: 13,
);

class _EqualizerTile extends StatelessWidget {
  const _EqualizerTile();

  static String summary(EqualizerController eq, AppLocalizations l) =>
      switch (eq.status) {
        EqStatus.unsupported => l.eqUnsupported,
        EqStatus.off => l.off,
        EqStatus.active => l.eqOn(presetLabel(eq.profile.name, l)),
        EqStatus.failed => l.eqFailed,
      };

  @override
  Widget build(BuildContext context) {
    final eq = context.watch<EqualizerController>();
    return TileBleed(
      child: ListTile(
        contentPadding: TileBleed.padding,
        title: Text(context.l.equalizer, style: _tileTitle),
        subtitle: Text(summary(eq, context.l), style: _tileSubtitle),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: Colors.white38,
        ),
        onTap: () => pushMotion(
          context,
          ScreenMotion.settings,
          (_) => const EqualizerPage(),
        ),
      ),
    );
  }
}

class _NormalizationTile extends StatelessWidget {
  const _NormalizationTile();

  Future<void> _pick(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final l = context.l;
    final chosen = await askChoice<NormalizationMode>(
      context,
      title: l.volumeNormalization,
      current: settings.normalization,
      choices: [
        for (final mode in NormalizationMode.values)
          (value: mode, label: _label(mode, l), detail: _detail(mode, l)),
      ],
    );
    if (chosen != null) await settings.setNormalization(chosen);
  }

  static String _label(NormalizationMode m, AppLocalizations l) => switch (m) {
    NormalizationMode.off => l.normOff,
    NormalizationMode.track => l.normTrack,
    NormalizationMode.album => l.normAlbum,
  };

  static String _detail(NormalizationMode m, AppLocalizations l) => switch (m) {
    NormalizationMode.off => l.normOffDetail,
    NormalizationMode.track => l.normTrackDetail,
    NormalizationMode.album => l.normAlbumDetail,
  };

  static String coverage(int tagged, int total, AppLocalizations l) =>
      total == 0
      ? l.gainCoverageNone
      : tagged == 0
      ? l.gainCoverageZero('$total')
      : l.gainCoverageSome('$tagged', '$total');

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final (tagged, total) = context.select<LibraryController, (int, int)>(
      (lib) => (lib.songs.where((s) => s.hasGain).length, lib.songs.length),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TileBleed(
          child: ListTile(
            contentPadding: TileBleed.padding,
            title: Text(context.l.volumeNormalization, style: _tileTitle),
            subtitle: Text(
              _label(settings.normalization, context.l),
              style: _tileSubtitle,
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white38,
            ),
            onTap: () => _pick(context),
          ),
        ),
        Text(
          context.l.normalizationBody(coverage(tagged, total, context.l)),
          style: _tileSubtitle,
        ),
      ],
    );
  }
}
