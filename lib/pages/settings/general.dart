import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../l10n/l10n.dart';
import '../../providers/settings_controller.dart';
import '../../providers/update_controller.dart';
import '../../providers/yoru_controller.dart';
import '../../services/yoru_messages/yoru_messenger.dart';
import '../../widgets/glass_popup.dart';
import '../../widgets/settings_scaffold.dart';
import '../yoru.dart';
import '../../widgets/rounded_ink.dart';
import '../../desktop_windows/window_hub.dart';

class GeneralPage extends StatelessWidget {
  const GeneralPage({super.key});

  static const _title = TextStyle(color: Colors.white, fontFamily: 'Inter');
  static const _subtitle = TextStyle(
    color: Colors.white54,
    fontFamily: 'Inter',
  );

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final windows = context.read<WindowHub?>();
    final l = context.l;
    return SettingsScaffold(
      title: l.settingsGeneral,
      children: [
        const _LanguageTile(),
        TileBleed(
          child: SwitchListTile(
            contentPadding: TileBleed.padding,
            title: Text(l.checkUpdatesTitle, style: _title),
            subtitle: Text(l.checkUpdatesBody, style: _subtitle),
            value: settings.autoUpdate,
            onChanged: settings.setAutoUpdate,
          ),
        ),
        TileBleed(
          child: SwitchListTile(
            contentPadding: TileBleed.padding,
            title: Text(l.smallUpdatesTitle, style: _title),
            subtitle: Text(l.smallUpdatesBody, style: _subtitle),
            value: settings.smallUpdates,
            onChanged: settings.autoUpdate ? settings.setSmallUpdates : null,
          ),
        ),
        _CheckNowTile(last: settings.lastUpdateCheck),
        TileBleed(
          child: SwitchListTile(
            contentPadding: TileBleed.padding,
            title: Text(l.hapticsTitle, style: _title),
            subtitle: Text(l.hapticsBody, style: _subtitle),
            value: settings.haptics,
            onChanged: settings.setHaptics,
          ),
        ),
        TileBleed(
          child: SwitchListTile(
            contentPadding: TileBleed.padding,
            title: Text(l.skipWelcomeTitle, style: _title),
            subtitle: Text(l.skipWelcomeBody, style: _subtitle),
            value: settings.skipWelcome,
            onChanged: settings.setSkipWelcome,
          ),
        ),
        if (windows != null) ...[
          TileBleed(
            child: SwitchListTile(
              contentPadding: TileBleed.padding,
              title: Text(l.windowSystemFrameTitle, style: _title),
              subtitle: Text(
                windows.frameNeedsRestart
                    ? l.windowReopenToApply
                    : l.windowSystemFrameBody,
                style: _subtitle,
              ),
              value: settings.systemFrame,
              onChanged: settings.setSystemFrame,
            ),
          ),
          TileBleed(
            child: SwitchListTile(
              contentPadding: TileBleed.padding,
              title: Text(l.playerOnTopTitle, style: _title),
              subtitle: Text(
                windows.onTopIgnored
                    ? l.playerOnTopUnsupported
                    : windows.onTopNeedsRestart
                    ? l.windowReopenToApply
                    : l.playerOnTopBody,
                style: _subtitle,
              ),
              value: settings.playerOnTop,
              onChanged: windows.setOnTop,
            ),
          ),
        ],
        if (YoruMessenger.supported) const _YoruMessagesTiles(),
        TileBleed(
          child: ListTile(
            contentPadding: TileBleed.padding,
            title: Text(l.yoru, style: _title),
            subtitle: Text(l.yoruTileBody, style: _subtitle),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white38,
            ),
            onTap: () =>
                pushMotion(context, ScreenMotion.yoru, (_) => const YoruPage()),
          ),
        ),
      ],
    );
  }
}

String lastCheckedLabel(
  DateTime? last,
  DateTime now, [
  AppLocalizations? words,
]) {
  final l = words ?? Language.english;
  if (last == null) return l.neverChecked;
  final d = now.difference(last);
  if (d.inMinutes < 1) return l.checkedJustNow;
  if (d.inHours < 1) return l.checkedMinutesAgo('${d.inMinutes}');
  if (d.inDays < 1) return l.checkedHoursAgo('${d.inHours}');
  if (d.inDays == 1) return l.checkedYesterday;
  if (d.inDays < 30) return l.checkedDaysAgo('${d.inDays}');
  return l.checkedOn('${last.day}/${last.month}/${last.year}');
}

class _CheckNowTile extends StatelessWidget {
  const _CheckNowTile({required this.last});

  final DateTime? last;

  @override
  Widget build(BuildContext context) {
    final updates = context.watch<UpdateController>();
    final progress = updates.downloadProgress;
    final busy = updates.checking || progress != null;
    final l = context.l;
    return TileBleed(
      child: ListTile(
        contentPadding: TileBleed.padding,
        title: Text(l.checkNow, style: GeneralPage._title),
        subtitle: Text(
          progress != null
              ? l.downloadingUpdate('${(progress * 100).floor()}')
              : updates.checking
              ? l.askingGithub
              : lastCheckedLabel(last, DateTime.now(), l),
          style: GeneralPage._subtitle,
        ),
        trailing: busy
            ? SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 2,
                  color: Colors.white70,
                ),
              )
            : const Icon(Icons.refresh_rounded, color: Colors.white70),
        onTap: busy ? null : updates.check,
      ),
    );
  }
}

class _YoruMessagesTiles extends StatelessWidget {
  const _YoruMessagesTiles();

  Future<void> _pick(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final l = context.l;
    final chosen = await askChoice<int>(
      context,
      title: l.yoruMessagesTitle,
      current: settings.messagesPerDay,
      choices: [
        for (final n in const [1, 2, 3])
          (value: n, label: l.messagesPerDay(n), detail: null),
      ],
    );
    if (chosen != null) await settings.setMessagesPerDay(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final yoruOn = context.select<YoruController, bool>((y) => y.enabled);
    final on = yoruOn && settings.yoruMessages;
    final l = context.l;
    return Column(
      children: [
        TileBleed(
          child: SwitchListTile(
            contentPadding: TileBleed.padding,
            title: Text(l.yoruMessagesTitle, style: GeneralPage._title),
            subtitle: Text(
              yoruOn ? l.yoruMessagesBody : l.yoruMessagesOff,
              style: GeneralPage._subtitle,
            ),
            value: on,
            onChanged: yoruOn ? settings.setYoruMessages : null,
          ),
        ),
        if (on)
          TileBleed(
            child: ListTile(
              contentPadding: TileBleed.padding,
              title: Text(l.howOften, style: GeneralPage._title),
              subtitle: Text(
                l.messagesPerDay(settings.messagesPerDay),
                style: GeneralPage._subtitle,
              ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: Colors.white38,
              ),
              onTap: () => _pick(context),
            ),
          ),
      ],
    );
  }
}

class _LanguageTile extends StatelessWidget {
  const _LanguageTile();

  Future<void> _pick(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final l = context.l;
    final current = settings.language;
    final chosen = await askChoice<String>(
      context,
      title: l.languageTitle,
      current: current,
      choices: [
        (value: Language.system, label: l.languageSystem, detail: null),
        for (final lang in Language.all)
          (value: lang.code, label: lang.name, detail: null),
      ],
    );
    if (chosen != null && chosen != current) {
      await settings.setLanguage(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = context.select<SettingsController, String>((s) => s.language);
    final l = context.l;
    return TileBleed(
      child: ListTile(
        contentPadding: TileBleed.padding,
        title: Text(l.languageTitle, style: GeneralPage._title),
        subtitle: Text(
          Language.byCode(code)?.name ?? l.languageSystem,
          style: GeneralPage._subtitle,
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: Colors.white38,
        ),
        onTap: () => _pick(context),
      ),
    );
  }
}
