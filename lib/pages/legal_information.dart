import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/links.dart';
import '../widgets/info_blocks.dart';
import 'licenses.dart';

class LegalPage extends StatelessWidget {
  const LegalPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        24,
        MediaQuery.paddingOf(context).top + 28,
        24,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        if (l.localeName != 'en') ...[
          InfoText(l.legalEnglishNote, dim: true),
          const SizedBox(height: 16),
        ],
        InfoSection(l.legalDataTitle, l.legalDataBody),
        InfoSection(l.legalInternetTitle, l.legalInternetBody),
        InfoSection(l.legalRoomTitle, l.legalRoomBody),
        InfoSection(l.yoruMessagesTitle, l.legalYoruBody),
        InfoSection(l.legalPermissionsTitle, l.legalPermissionsBody),
        InfoSection(
          l.legalLicenseTitle,
          l.legalLicenseBody,
          extra: Column(
            children: [
              InfoLink(
                icon: Icons.description_outlined,
                label: l.readGplLicense,
                onTap: () => Links.open(context, Links.license),
              ),
              InfoLink(
                icon: Icons.code_rounded,
                label: l.sourceCode,
                detail: 'github.com/melodimistis/foryou_music',
                onTap: () => Links.open(context, Links.repo),
              ),
            ],
          ),
        ),
        InfoSection(l.legalNameTitle, l.legalNameBody),
        InfoSection(l.legalWarrantyTitle, l.legalWarrantyBody),
        InfoSection(
          l.thirdPartyLicenses,
          l.legalThirdPartyBody,
          extra: InfoLink(
            icon: Icons.inventory_2_outlined,
            label: l.viewThirdPartyLicenses,
            onTap: () => LicensesPage.open(context),
          ),
        ),
      ],
    );
  }
}
