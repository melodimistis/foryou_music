import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/format.dart';
import '../app/layout.dart';
import '../models/song.dart';
import '../providers/collections_controller.dart';
import 'glass_popup.dart';
import '../l10n/l10n.dart';

Future<void> editNote(BuildContext context, Song song) async {
  final collections = context.read<CollectionsController>();
  final initial = collections.noteOf(song.id);
  final result = AppLayout.on(context) == AppLayout.desktop
      ? await showGlassDialog<String>(
          context,
          width: 480,
          builder: (_) => NoteSheet(song: song, initial: initial, dialog: true),
        )
      : await showGlassSheet<String>(
          context,
          builder: (_) => NoteSheet(song: song, initial: initial),
        );
  if (result != null) await collections.setNote(song.id, result);
}

class NoteSheet extends StatefulWidget {
  const NoteSheet({
    super.key,
    required this.song,
    this.initial,
    this.dialog = false,
  });

  final Song song;
  final String? initial;
  final bool dialog;

  @override
  State<NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<NoteSheet> {
  late final _text = TextEditingController(text: widget.initial ?? '');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.initial != null;
    final mini = AppLayout.on(context) == AppLayout.mini;
    return GlassPopup(
      sheet: !widget.dialog,
      scroll: false,
      title: context.l.note,
      caption:
          '${widget.song.title} · ${artistOrUnknown(widget.song.artist, context.l)}',
      primary: (
        label: context.l.saveNote,
        onPressed: () => Navigator.of(context).pop(_text.text),
      ),
      secondary: !existing
          ? null
          : (
              label: context.l.removeNote,
              onPressed: () => Navigator.of(context).pop(''),
            ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.35,
        ),
        child: TextField(
          controller: _text,
          autofocus: !existing,
          maxLength: CollectionsController.noteLimit,
          minLines: mini ? 2 : 5,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          cursorColor: Colors.white,
          style: const TextStyle(
            color: Colors.white,
            fontFamily: 'Inter',
            fontSize: 16,
            height: 1.5,
          ),
          decoration: InputDecoration(
            hintText: context.l.noteHint,
            hintStyle: const TextStyle(
              color: Colors.white54,
              fontFamily: 'Inter',
            ),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            isCollapsed: true,
            counterStyle: const TextStyle(
              color: Colors.white54,
              fontFamily: 'Inter',
              fontSize: 11,
            ),
          ),
        ),
      ),
    );
  }
}
