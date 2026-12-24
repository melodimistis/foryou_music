import 'package:flutter/material.dart';

import '../app/motion.dart';
import '../l10n/l10n.dart';
import '../pages/aboutus.dart';
import '../pages/commitment.dart';
import '../pages/legal_information.dart';
import '../pages/room.dart';
import '../pages/settings/settings.dart';
import '../pages/yoru.dart';
import 'detail_scaffold.dart';

enum ShellPage {
  room(Icons.groups_outlined, ScreenMotion.room),
  legal(Icons.gavel_rounded, ScreenMotion.info),
  commitment(Icons.verified_user_outlined, ScreenMotion.info),
  about(Icons.info_outline_rounded, ScreenMotion.info),
  settings(Icons.settings_outlined, ScreenMotion.settings),
  yoru(Icons.face_unlock_outlined, ScreenMotion.yoru);

  const ShellPage(this.icon, this.motion);

  static const menu = [room, legal, commitment, about, settings];

  final IconData icon;
  final ScreenMotion motion;

  String label(AppLocalizations l) => switch (this) {
    room => l.room,
    legal => l.navLegal,
    commitment => l.navCommitment,
    about => l.navAboutUs,
    settings => l.navSettings,
    yoru => l.yoru,
  };

  Widget _info(BuildContext context, Widget body) =>
      DetailScaffold(title: label(context.l), showDock: false, body: body);

  Widget build(BuildContext context) => switch (this) {
    room => const RoomPage(),
    legal => _info(context, const LegalPage()),
    commitment => _info(
      context,
      CommitmentPage(
        heading: false,
        onReadLegal: () => Navigator.of(context).push(legal.route()),
      ),
    ),
    about => _info(context, const AboutUsPage()),
    settings => const SettingsPage(),
    yoru => const YoruPage(),
  };

  MotionRoute<void> route() => MotionRoute(motion: motion, builder: build);
}
