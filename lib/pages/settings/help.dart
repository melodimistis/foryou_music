import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../providers/notice_controller.dart';
import '../../services/links.dart';
import '../../widgets/info_blocks.dart';
import '../../widgets/settings_scaffold.dart';
import '../../l10n/l10n.dart';
import '../../widgets/tips.dart';

class Faq {
  const Faq(this.question, this.answer);

  final String question;
  final String answer;
}

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  static List<(String, List<Faq>)> groupsIn(AppLocalizations l) => [
    (
      l.helpGroup9,
      [
        Faq(l.helpQ9_0, l.helpA9_0),
        if (defaultTargetPlatform == TargetPlatform.android)
          Faq(l.helpQ9_1, l.helpA9_1),
        if (Tip.onTouch) Faq(l.helpQ9_2, l.helpA9_2),
        if (defaultTargetPlatform == TargetPlatform.linux)
          Faq(l.helpQ9_3, l.helpA9_3),
        Faq(l.helpQ9_4, l.helpA9_4),
        Faq(l.helpQ9_5, l.helpA9_5),
      ],
    ),
    (
      l.helpGroup0,
      [
        Faq(l.helpQ0_0, l.helpA0_0),
        Faq(l.helpQ0_1, l.helpA0_1),
        Faq(l.helpQ0_2, l.helpA0_2),
        Faq(l.helpQ0_3, l.helpA0_3),
      ],
    ),
    (
      l.helpGroup1,
      [
        Faq(l.helpQ1_0, Tip.onTouch ? l.helpA1_0 : l.helpA1_0Pointer),
        Faq(l.helpQ1_1, l.helpA1_1),
        Faq(l.helpQ1_2, l.helpA1_2),
        Faq(l.helpQ1_3, l.helpA1_3),
        Faq(l.helpQ1_4, l.helpA1_4),
        Faq(l.helpQ1_5, l.helpA1_5),
        Faq(l.helpQ1_6, l.helpA1_6),
      ],
    ),
    (
      l.helpGroup2,
      [
        Faq(l.helpQ2_0, l.helpA2_0),
        Faq(l.helpQ2_1, l.helpA2_1),
        Faq(l.helpQ2_2, l.helpA2_2),
        Faq(l.helpQ2_3, l.helpA2_3),
        Faq(l.helpQ2_4, l.helpA2_4),
      ],
    ),
    (
      l.helpGroup3,
      [
        Faq(l.helpQ3_0, l.helpA3_0),
        Faq(l.helpQ3_1, l.helpA3_1),
        Faq(l.helpQ3_2, l.helpA3_2),
      ],
    ),
    (
      l.helpGroup4,
      [
        Faq(l.helpQ4_0, l.helpA4_0),
        Faq(l.helpQ4_1, l.helpA4_1),
        Faq(l.helpQ4_2, l.helpA4_2),
        Faq(l.helpQ4_3, l.helpA4_3),
        Faq(l.helpQ4_4, l.helpA4_4),
        Faq(l.helpQ4_5, l.helpA4_5),
      ],
    ),
    (
      l.helpGroup8,
      [
        Faq(l.helpQ8_0, l.helpA8_0),
        Faq(l.helpQ8_5, l.helpA8_5),
        Faq(l.helpQ8_1, l.helpA8_1),
        Faq(l.helpQ8_2, l.helpA8_2),
        Faq(l.helpQ8_3, l.helpA8_3),
        Faq(l.helpQ8_4, l.helpA8_4),
      ],
    ),
    (
      l.helpGroup5,
      [
        Faq(l.helpQ5_0, l.helpA5_0),
        Faq(l.helpQ5_1, l.helpA5_1),
        Faq(l.helpQ5_2, l.helpA5_2),
        Faq(l.helpQ5_3, l.helpA5_3),
        Faq(l.helpQ5_4, l.helpA5_4),
      ],
    ),
    (
      l.helpGroup6,
      [
        Faq(l.helpQ6_0, l.helpA6_0),
        Faq(l.helpQ6_1, l.helpA6_1),
        Faq(l.helpQ6_2, l.helpA6_2),
        Faq(l.helpQ6_3, l.helpA6_3),
      ],
    ),
    (
      l.helpGroup7,
      [
        Faq(l.helpQ7_0, l.helpA7_0),
        Faq(l.helpQ7_1, l.helpA7_1),
        Faq(l.helpQ7_2, l.helpA7_2),
      ],
    ),
  ];

  Future<void> _copyInfo(BuildContext context) async {
    final notices = context.read<NoticeController>();
    final copied = context.l.appInfoCopied;
    final info = await PackageInfo.fromPlatform();
    final text = [
      'ForYou Music ${info.version} (${info.buildNumber})',
      'Platform: ${Platform.operatingSystem}',
      'OS: ${Platform.operatingSystemVersion}',
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    notices.show(copied, icon: Icons.copy_rounded);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return SettingsScaffold(
      title: l.settingsHelp,
      children: [
        for (final (name, faqs) in groupsIn(l)) ...[
          _GroupTitle(name),
          _FaqCard(faqs: faqs),
        ],
        const SizedBox(height: 8),
        _GroupTitle(l.reportProblem),
        InfoText(l.reportProblemBody),
        const SizedBox(height: 4),
        InfoLink(
          icon: Icons.bug_report_outlined,
          label: l.openGithubIssues,
          onTap: () => Links.open(context, Links.issues),
        ),
        InfoLink(
          icon: Icons.content_copy_rounded,
          label: l.copyAppInfo,
          detail: l.copyAppInfoDetail,
          onTap: () => _copyInfo(context),
        ),
        _GroupTitle(l.stillNeedHelp),
        InfoText(l.contactDeveloper),
        const SizedBox(height: 4),
        InfoLink(
          icon: Icons.send_rounded,
          label: Links.contactName,
          detail: 'Telegram',
          onTap: () => Links.open(context, Links.contact),
        ),
        _GroupTitle(l.communityTitle),
        InfoText(l.communityBody),
        const SizedBox(height: 4),
        InfoLink(
          icon: Icons.forum_outlined,
          label: Links.communityName,
          detail: l.communityDetail,
          onTap: () => Links.open(context, Links.community),
        ),
      ],
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 12),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontFamily: 'Inter',
            fontSize: 21,
            fontWeight: FontWeight.w800,
            height: 1.25,
          ),
        ),
      ),
    );
  }
}

class _FaqCard extends StatelessWidget {
  const _FaqCard({required this.faqs});

  final List<Faq> faqs;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, faq) in faqs.indexed) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                endIndent: 16,
                color: Colors.white10,
              ),
            _FaqTile(faq: faq),
          ],
        ],
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.faq});

  final Faq faq;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.fromLTRB(16, 2, 12, 2),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedAlignment: Alignment.centerLeft,
      iconColor: Colors.white,
      collapsedIconColor: Colors.white54,
      title: Text(
        faq.question,
        style: const TextStyle(
          color: Colors.white,
          fontFamily: 'Inter',
          fontSize: 15,
          fontWeight: FontWeight.w500,
          height: 1.35,
        ),
      ),
      children: [InfoText(faq.answer)],
    );
  }
}
