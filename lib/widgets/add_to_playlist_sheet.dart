import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/layout.dart';
import '../providers/collections_controller.dart';
import '../providers/notice_controller.dart';
import 'glass_popup.dart';
import '../l10n/l10n.dart';

Future<String?> askPlaylistName(
  BuildContext context, {
  String? title,
  String initial = '',
  String? action,
}) => showGlassDialog<String>(
  context,
  builder: (_) => _PlaylistNameDialog(
    title: title ?? context.l.newPlaylist,
    initial: initial,
    action: action ?? context.l.create,
  ),
);

class _PlaylistNameDialog extends StatefulWidget {
  const _PlaylistNameDialog({
    required this.title,
    required this.initial,
    required this.action,
  });

  final String title;
  final String initial;
  final String action;

  @override
  State<_PlaylistNameDialog> createState() => _PlaylistNameDialogState();
}

class _PlaylistNameDialogState extends State<_PlaylistNameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GlassPopup(
      title: widget.title,
      oneLine: true,
      primary: (
        label: widget.action,
        onPressed: () => Navigator.of(context).pop(_controller.text),
      ),
      secondary: (
        label: context.l.cancel,
        onPressed: () => Navigator.of(context).pop(),
      ),
      child: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: context.l.playlistName),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
    );
  }
}

Future<void> showAddToPlaylist(
  BuildContext context,
  List<String> songIds,
) async {
  final collections = context.read<CollectionsController>();
  final notices = context.read<NoticeController>();
  final count = songIds.length;
  final l = context.l;
  final what = l.songCount(count);

  final sheet = AppLayout.on(context) == AppLayout.phone;
  Widget choices(BuildContext context) => GlassPopup(
    sheet: sheet,
    flush: true,
    title: l.addToPlaylistTitle,
    child: Column(
      children: [
        _PlaylistTile(
          icon: Icons.add_rounded,
          title: l.newPlaylist,
          onTap: () => Navigator.of(context).pop(''),
        ),
        for (final p in collections.playlists)
          _PlaylistTile(
            icon: Icons.queue_music_rounded,
            title: p.name,
            detail: l.songCount(p.songIds.length),
            onTap: () => Navigator.of(context).pop(p.id),
          ),
      ],
    ),
  );

  final choice = sheet
      ? await showGlassSheet<String>(context, builder: choices)
      : await showGlassDialog<String>(context, builder: choices);
  if (choice == null || !context.mounted) return;

  if (choice.isEmpty) {
    final name = await askPlaylistName(context);
    if (name == null || name.trim().isEmpty) return;
    final p = await collections.createPlaylist(name, songIds: songIds);
    notices.show(
      l.addedToPlaylist(what, p.name),
      icon: Icons.queue_music_rounded,
    );
    return;
  }

  final added = await collections.addToPlaylist(choice, songIds);
  final name = collections.playlistById(choice)?.name ?? l.playlistFallbackName;
  notices.show(
    added == 0
        ? l.alreadyInPlaylist(name)
        : l.addedToPlaylist(l.songCount(added), name),
    icon: Icons.queue_music_rounded,
  );
}

class _PlaylistTile extends StatelessWidget {
  const _PlaylistTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.detail,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final detail = this.detail;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: ListTile(
        leading: Icon(
          icon,
          color: detail == null ? Colors.white : Colors.white70,
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: detail == null ? null : Text(detail),
        onTap: onTap,
      ),
    );
  }
}
