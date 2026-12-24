import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/notice_controller.dart';
import '../l10n/l10n.dart';

class Links {
  Links._();

  static const repo = 'https://github.com/melodimistis/foryou_music';
  static const releases = '$repo/releases';
  static const issues = '$repo/issues';
  static const license = '$repo/blob/main/LICENSE';
  static const contact = 'https://t.me/melodimistis';
  static const contactName = 'xe';
  static const community = 'https://t.me/foryoumusicgg';
  static const communityName = 'foryoumusic.gg';
  static const developer = 'melodimistis';

  static Future<void> open(BuildContext context, String url) =>
      openWith(context.read<NoticeController>(), url);

  static Future<void> openWith(NoticeController notices, String url) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (opened) return;
    await Clipboard.setData(ClipboardData(text: url));
    notices.show(Language.current.linkCopied, icon: Icons.copy_rounded);
  }
}
