import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../app/format.dart';
import '../../models/music_source.dart';
import '../../providers/library_controller.dart';
import '../../providers/notice_controller.dart';
import '../../providers/settings_controller.dart';
import '../../widgets/add_folder_flow.dart';
import '../../services/covers/cover_store.dart';
import '../../widgets/glass_popup.dart';
import '../../widgets/settings_scaffold.dart';
import '../../app/motion.dart';
import 'help.dart';
import '../../widgets/rounded_ink.dart';
import '../../l10n/l10n.dart';

class StoragePage extends StatelessWidget {
  const StoragePage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryController>();
    final sources = lib.sources;
    final last = lib.lastResult;
    final l = context.l;

    return SettingsScaffold(
      title: l.settingsStorage,
      children: [
        Text(
          l.musicFolders,
          style: const TextStyle(
            color: Colors.white,
            fontFamily: 'Inter',
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l.musicFoldersBody,
          style: const TextStyle(color: Colors.white54, fontFamily: 'Inter'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: lib.isScanning ? null : () => addMusicFolder(context),
          icon: const Icon(Icons.create_new_folder_outlined),
          label: Text(
            l.addMusicFolder,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (lib.isScanning) ...[
          const SizedBox(height: 16),
          const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(2)),
            child: LinearProgressIndicator(
              minHeight: 3,
              color: Colors.white,
              backgroundColor: Colors.white12,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l.scanningMusic,
            style: const TextStyle(color: Colors.white54, fontFamily: 'Inter'),
          ),
        ],
        const SizedBox(height: 16),
        if (sources.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              l.noFolderYet,
              style: const TextStyle(
                color: Colors.white38,
                fontFamily: 'Inter',
              ),
            ),
          ),
        for (final source in sources)
          _SourceCard(
            source: source,
            songs: lib.songCountOf(source.id),
            reachable: lib.isSourceReachable(source.id),
            busy: lib.isScanning,
          ),
        if (last != null && !lib.isScanning) ...[
          const SizedBox(height: 8),
          Text(
            _summary(
              l,
              last.added,
              last.updated,
              last.relinked,
              last.removedIds.length,
            ),
            style: const TextStyle(
              color: Colors.white38,
              fontFamily: 'Inter',
              fontSize: 12,
            ),
          ),
        ],
        const SizedBox(height: 12),
        _CloudHint(),
        const SizedBox(height: 28),
        _HideSection(hidden: lib.hiddenCount, busy: lib.isScanning),
        const SizedBox(height: 28),
        Text(
          l.spaceAndHistory,
          style: const TextStyle(
            color: Colors.white,
            fontFamily: 'Inter',
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        _CoverCacheTile(busy: lib.isScanning),
        _ResetHistoryTile(busy: lib.isScanning),
      ],
    );
  }

  static String _summary(
    AppLocalizations l,
    int added,
    int updated,
    int relinked,
    int removed,
  ) {
    final parts = [
      if (added > 0) l.scanAdded('$added'),
      if (updated > 0) l.scanUpdated('$updated'),
      if (relinked > 0) l.scanMoved('$relinked'),
      if (removed > 0) l.scanGone('$removed'),
    ];
    return parts.isEmpty
        ? l.lastScanNothing
        : l.lastScan(parts.join(l.listComma));
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.source,
    required this.songs,
    required this.reachable,
    required this.busy,
  });

  final MusicSource source;
  final int songs;
  final bool reachable;
  final bool busy;

  String get _path {
    final uri = Uri.tryParse(source.rootUri);
    return uri != null && uri.scheme == 'file'
        ? uri.toFilePath()
        : source.rootUri;
  }

  Future<void> _remove(BuildContext context) async {
    final lib = context.read<LibraryController>();
    final notices = context.read<NoticeController>();
    final l = context.l;
    final ok = await confirmAction(
      context,
      title: l.removeFolderTitle(source.label),
      body: l.removeFolderBody,
      action: l.remove,
    );
    if (!ok) return;
    await lib.removeSource(source.id);
    notices.show(
      l.removedFolder(source.label),
      icon: Icons.folder_off_outlined,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          Icon(
            reachable ? Icons.folder_rounded : Icons.folder_off_outlined,
            color: Colors.white70,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white38,
                    fontFamily: 'Inter',
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  reachable
                      ? context.l.songCount(songs)
                      : context.l.folderUnavailable('$songs'),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontFamily: 'Inter',
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: context.l.rescan,
            color: Colors.white,
            onPressed: busy
                ? null
                : () => context.read<LibraryController>().scanSource(source.id),
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: context.l.remove,
            color: Colors.white,
            onPressed: busy ? null : () => _remove(context),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}

const _tileTitle = TextStyle(color: Colors.white, fontFamily: 'Inter');
const _tileSubtitle = TextStyle(
  color: Colors.white54,
  fontFamily: 'Inter',
  fontSize: 12,
);

class _CloudHint extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return RoomyInk(
      onTap: () =>
          pushMotion(context, ScreenMotion.settings, (_) => const HelpPage()),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            const Icon(Icons.cloud_outlined, color: Colors.white38, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.l.cloudHint,
                style: const TextStyle(
                  color: Colors.white38,
                  fontFamily: 'Inter',
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverCacheTile extends StatefulWidget {
  const _CoverCacheTile({required this.busy});

  final bool busy;

  @override
  State<_CoverCacheTile> createState() => _CoverCacheTileState();
}

class _CoverCacheTileState extends State<_CoverCacheTile> {
  late Future<int> _size = CoverStore.size();

  @override
  void didUpdateWidget(_CoverCacheTile old) {
    super.didUpdateWidget(old);
    if (old.busy != widget.busy) _size = CoverStore.size();
  }

  Future<void> _clear() async {
    final lib = context.read<LibraryController>();
    final notices = context.read<NoticeController>();
    final l = context.l;
    final ok = await confirmAction(
      context,
      title: l.clearCoverCacheTitle,
      body: l.clearCoverCacheBody,
      action: l.clear,
    );
    if (!ok || !mounted) return;
    setState(() => _size = Future.value(0));
    final done = await lib.clearCoverCache();
    PaintingBinding.instance.imageCache.clear();
    if (!mounted) return;
    setState(() => _size = CoverStore.size());
    notices.show(
      done ? l.coversRebuilt : l.waitForScan,
      icon: Icons.image_outlined,
    );
  }

  @override
  Widget build(BuildContext context) {
    return TileBleed(
      child: ListTile(
        contentPadding: TileBleed.padding,
        leading: const Icon(Icons.image_outlined, color: Colors.white70),
        title: Text(context.l.coverCache, style: _tileTitle),
        subtitle: FutureBuilder<int>(
          future: _size,
          builder: (context, snap) => Text(
            snap.hasData
                ? context.l.bytesUsed(formatBytes(snap.data!))
                : context.l.measuring,
            style: _tileSubtitle,
          ),
        ),
        trailing: TextButton(
          onPressed: widget.busy ? null : _clear,
          child: Text(context.l.clear),
        ),
      ),
    );
  }
}

class _ResetHistoryTile extends StatelessWidget {
  const _ResetHistoryTile({required this.busy});

  final bool busy;

  Future<void> _reset(BuildContext context) async {
    final lib = context.read<LibraryController>();
    final notices = context.read<NoticeController>();
    final l = context.l;
    final ok = await confirmAction(
      context,
      title: l.resetHistoryTitle,
      body: l.resetHistoryBody,
      action: l.reset,
    );
    if (!ok) return;
    await lib.resetPlayHistory();
    notices.show(l.historyCleared, icon: Icons.history_rounded);
  }

  @override
  Widget build(BuildContext context) {
    return TileBleed(
      child: ListTile(
        contentPadding: TileBleed.padding,
        leading: const Icon(Icons.history_rounded, color: Colors.white70),
        title: Text(context.l.playHistory, style: _tileTitle),
        subtitle: Text(context.l.playHistoryBody, style: _tileSubtitle),
        trailing: TextButton(
          onPressed: busy ? null : () => _reset(context),
          child: Text(context.l.reset),
        ),
      ),
    );
  }
}

class _HideSection extends StatelessWidget {
  const _HideSection({required this.hidden, required this.busy});

  final int hidden;
  final bool busy;

  static String _shortLabel(AppLocalizations l, int seconds) =>
      seconds == 0 ? l.off : l.underSeconds('$seconds');

  Future<void> _pickShort(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final l = context.l;
    final chosen = await askChoice<int>(
      context,
      title: l.hideShortAudio,
      current: settings.hideShortSeconds,
      choices: [
        for (final s in SettingsController.hideShortChoices)
          (value: s, label: _shortLabel(l, s), detail: null),
      ],
    );
    if (chosen != null) await settings.setHideShortSeconds(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final excluded = settings.excludedFolders;
    final l = context.l;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.hideFromLibrary,
          style: const TextStyle(
            color: Colors.white,
            fontFamily: 'Inter',
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          hidden == 0 ? l.hideFromLibraryBody : l.filesHidden(hidden),
          style: const TextStyle(color: Colors.white54, fontFamily: 'Inter'),
        ),
        const SizedBox(height: 8),
        TileBleed(
          child: ListTile(
            contentPadding: TileBleed.padding,
            title: Text(l.shortAudio, style: _tileTitle),
            subtitle: Text(
              settings.hideShortSeconds == 0
                  ? l.off
                  : l.unlessAlbum(_shortLabel(l, settings.hideShortSeconds)),
              style: _tileSubtitle,
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white38,
            ),
            onTap: () => _pickShort(context),
          ),
        ),
        TileBleed(
          child: SwitchListTile(
            contentPadding: TileBleed.padding,
            title: Text(l.voiceNotesTitle, style: _tileTitle),
            subtitle: Text(l.voiceNotesBody, style: _tileSubtitle),
            value: settings.hideSystemFolders,
            onChanged: settings.setHideSystemFolders,
          ),
        ),
        for (final folder in excluded)
          TileBleed(
            child: ListTile(
              contentPadding: TileBleed.padding,
              leading: const Icon(
                Icons.visibility_off_outlined,
                color: Colors.white54,
              ),
              title: Text(
                p.basename(folder),
                style: _tileTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                folder,
                style: _tileSubtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                tooltip: l.showAgain,
                color: Colors.white,
                icon: const Icon(Icons.close_rounded),
                onPressed: () => settings.includeFolder(folder),
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TileBleed(
            child: TextButton.icon(
              style: TextButton.styleFrom(
                padding: TileBleed.padding,
                alignment: Alignment.centerLeft,
              ),
              onPressed: busy ? null : () => hideMusicFolder(context),
              icon: const Icon(Icons.create_new_folder_outlined),
              label: Text(
                l.hideAFolder,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
