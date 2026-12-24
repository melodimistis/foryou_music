import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:foryou_music/app/theme.dart';
import 'package:foryou_music/providers/yoru_controller.dart';
import 'package:foryou_music/widgets/mini_shell.dart';
import 'package:foryou_music/widgets/settings_scaffold.dart';
import 'package:foryou_music/widgets/yoru_avatar.dart';
import '../widgets/rounded_ink.dart';
import '../l10n/l10n.dart';

class YoruPage extends StatefulWidget {
  const YoruPage({super.key});

  @override
  State<YoruPage> createState() => _YoruPageState();
}

class _YoruPageState extends State<YoruPage> {
  static const _genreOptions = [
    'Pop',
    'Rock',
    'Hip-Hop',
    'R&B',
    'Indie',
    'Lo-fi',
    'Jazz',
    'Klasik',
    'EDM',
    'K-Pop',
    'J-Pop',
    'Metal',
  ];

  late final Set<String> _selected;

  @override
  void initState() {
    super.initState();
    final yoru = context.read<YoruController>();
    _selected = yoru.genres.toSet();
    WidgetsBinding.instance.addPostFrameCallback((_) => yoru.markIntroSeen());
  }

  void _toggleGenre(String genre, bool selected) {
    setState(() {
      selected ? _selected.add(genre) : _selected.remove(genre);
    });
    context.read<YoruController>().setGenres(_selected.toList());
  }

  @override
  Widget build(BuildContext context) {
    final yoru = context.watch<YoruController>();

    return SettingsScaffold(
      title: context.l.yoru,
      spot: RailSpot.yoru,
      children: [
        const Center(child: SizedBox(height: 72, child: YoruAvatar(size: 72))),
        const SizedBox(height: 16),
        Text(
          yoru.enabled ? context.l.yoruHello : context.l.yoruResting,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white70,
            fontFamily: 'Inter',
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 24),
        TileBleed(
          child: SwitchListTile(
            contentPadding: TileBleed.padding,
            title: Text(
              context.l.yoruCompanyMe,
              style: const TextStyle(color: Colors.white, fontFamily: 'Inter'),
            ),
            value: yoru.enabled,
            onChanged: yoru.setEnabled,
          ),
        ),
        const SizedBox(height: 24),
        Text(
          context.l.yoruGenreQuestion,
          style: const TextStyle(
            color: Colors.white,
            fontFamily: 'Inter',
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.l.yoruCanSkip,
          style: const TextStyle(
            color: Colors.white38,
            fontFamily: 'Inter',
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final genre in _genreOptions)
              FilterChip(
                label: Text(genre),
                selected: _selected.contains(genre),
                onSelected: (value) => _toggleGenre(genre, value),
                labelStyle: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'Inter',
                ),
                backgroundColor: Colors.white.withValues(alpha: 0.05),
                selectedColor: AppColors.accent.withValues(alpha: 0.3),
                checkmarkColor: Colors.white,
                side: BorderSide.none,
              ),
          ],
        ),
        const SizedBox(height: 32),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l.yoruDone),
        ),
      ],
    );
  }
}
