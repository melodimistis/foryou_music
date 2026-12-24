import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../easter_eggs/egg_lab_page.dart';
import '../providers/notice_controller.dart';
import '../services/links.dart';
import '../widgets/foryou_logo.dart';
import '../widgets/info_blocks.dart';
import '../widgets/yoru_avatar.dart';
import '../l10n/l10n.dart';

class AboutUsPage extends StatelessWidget {
  const AboutUsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        24,
        MediaQuery.paddingOf(context).top + 28,
        24,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: GestureDetector(
            onLongPress: EggLabPage.available
                ? () => EggLabPage.open(context)
                : null,
            child: const ForYouLogo(size: 72),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'ForYou Music',
          style: TextStyle(
            color: Colors.white,
            fontFamily: 'Inter',
            fontSize: 24,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: kDebugMode ? () => _previewUpdate(context) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (context, snap) => Text(
                snap.hasData
                    ? context.l.versionLabel(
                        '${snap.data!.version} (${snap.data!.buildNumber})',
                      )
                    : context.l.versionPlain,
                style: const TextStyle(
                  color: Colors.white38,
                  fontFamily: 'Inter',
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        InfoText(context.l.aboutBody),
        const SizedBox(height: 12),
        Text(
          context.l.motto,
          style: const TextStyle(
            color: Colors.white,
            fontFamily: 'Inter',
            fontSize: 15,
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 28),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const YoruAvatar(size: 48),
            const SizedBox(width: 14),
            Expanded(
              child: InfoSection(context.l.meetYoru, context.l.aboutYoruBody),
            ),
          ],
        ),
        InfoSection(context.l.comingSomeday, context.l.comingSomedayBody),
        InfoHeading(context.l.links),
        const SizedBox(height: 4),
        InfoLink(
          icon: Icons.code_rounded,
          label: 'GitHub',
          detail: context.l.sourceCode,
          onTap: () => Links.open(context, Links.repo),
        ),
        InfoLink(
          icon: Icons.new_releases_outlined,
          label: context.l.releases,
          detail: context.l.releasesDetail,
          onTap: () => Links.open(context, Links.releases),
        ),
        InfoLink(
          icon: Icons.bug_report_outlined,
          label: context.l.issues,
          detail: context.l.issuesDetail,
          onTap: () => Links.open(context, Links.issues),
        ),
        const SizedBox(height: 20),
        InfoHeading(context.l.communityTitle),
        const SizedBox(height: 6),
        InfoText(context.l.communityBody),
        const SizedBox(height: 4),
        InfoLink(
          icon: Icons.forum_outlined,
          label: Links.communityName,
          detail: context.l.communityDetail,
          onTap: () => Links.open(context, Links.community),
        ),
        const SizedBox(height: 28),
        Text(
          context.l.developedBy(Links.developer),
          style: const TextStyle(
            color: Colors.white70,
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        InfoText(context.l.freeSoftware, dim: true),
      ],
    );
  }

  void _previewUpdate(BuildContext context) {
    final notices = context.read<NoticeController>();
    notices.showUpdate(
      title: 'Update available',
      message:
          'ForYou Music 1.1.0 is ready. Preview only, nothing is downloaded.',
      actionLabel: 'GitHub',
      onAction: () => notices.show(
        'Preview: this would open the release page',
        icon: Icons.open_in_new_rounded,
      ),
    );
  }
}
