import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../providers/library_controller.dart';
import '../providers/notice_controller.dart';
import '../providers/settings_controller.dart';
import '../services/storage_permission.dart';
import '../l10n/l10n.dart';

Future<void> addMusicFolder(BuildContext context) async {
  final lib = context.read<LibraryController>();
  final notices = context.read<NoticeController>();
  final l = context.l;

  if (!await ensureAudioPermission()) {
    notices.show(l.audioPermissionNeeded, icon: Icons.lock_outline_rounded);
    return;
  }

  final path = await FilePicker.getDirectoryPath(
    dialogTitle: l.chooseMusicFolder,
  );
  if (path == null) return;
  if (path == '/') {
    notices.show(l.folderProtected, icon: Icons.folder_off_outlined);
    return;
  }

  final source = await lib.addLocalFolder(path);
  final error = lib.lastError;
  if (error != null) {
    notices.show(error, icon: Icons.error_outline_rounded);
  } else if (source != null) {
    final count = lib.songCountOf(source.id);
    notices.show(
      l.foundSongsIn(l.songCount(count), source.label),
      icon: Icons.library_music_rounded,
    );
  }
}

Future<void> hideMusicFolder(BuildContext context) async {
  final lib = context.read<LibraryController>();
  final settings = context.read<SettingsController>();
  final notices = context.read<NoticeController>();
  final l = context.l;

  final path = await FilePicker.getDirectoryPath(
    dialogTitle: l.chooseFolderToHide,
  );
  if (path == null) return;
  final inside = lib.sources.any((s) {
    final root = Uri.tryParse(s.rootUri);
    if (root == null || root.scheme != 'file') return false;
    return p.isWithin(root.toFilePath(), path);
  });
  if (!inside) {
    notices.show(l.pickFolderInside, icon: Icons.folder_off_outlined);
    return;
  }
  await settings.excludeFolder(p.normalize(path));
  notices.show(
    l.hiddenFolder(p.basename(path)),
    icon: Icons.visibility_off_outlined,
  );
}
