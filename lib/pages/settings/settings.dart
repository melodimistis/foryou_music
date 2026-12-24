import 'package:flutter/material.dart';
import 'package:foryou_music/app/motion.dart';
import 'package:foryou_music/pages/settings/audio_quality.dart';
import 'package:foryou_music/pages/settings/help.dart';
import 'package:foryou_music/pages/settings/general.dart';
import 'package:foryou_music/pages/settings/storage.dart';
import 'package:foryou_music/widgets/settings_scaffold.dart';
import '../../widgets/rounded_ink.dart';
import '../../l10n/l10n.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Widget _tile(BuildContext context, IconData icon, String title, Widget page) {
    return TileBleed(
      child: ListTile(
        contentPadding: TileBleed.padding,
        leading: Icon(icon, color: Colors.white70),
        title: Text(
          title,
          style: const TextStyle(color: Colors.white, fontFamily: 'Inter'),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: Colors.white38,
        ),
        onTap: () => pushMotion(context, ScreenMotion.settings, (_) => page),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SettingsScaffold(
      title: context.l.navSettings,
      children: [
        _tile(
          context,
          Icons.tune_rounded,
          context.l.settingsGeneral,
          const GeneralPage(),
        ),
        _tile(
          context,
          Icons.graphic_eq_rounded,
          context.l.settingsAudioQuality,
          const AudioQualityPage(),
        ),
        _tile(
          context,
          Icons.storage_rounded,
          context.l.settingsStorage,
          const StoragePage(),
        ),
        _tile(
          context,
          Icons.help_center_rounded,
          context.l.settingsHelp,
          const HelpPage(),
        ),
      ],
    );
  }
}
