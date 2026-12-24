import 'package:flutter/material.dart';
import 'package:foryou_music/app/theme.dart';
import 'package:foryou_music/pages/libraries.dart';
import 'package:foryou_music/providers/shell_controller.dart';
import '../l10n/l10n.dart';
import 'faded_edges.dart';

class SideNavbar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onYoruTap;
  final VoidCallback onSettingsTap;
  final VoidCallback? onRoomTap;
  final bool yoruSelected;
  final bool settingsSelected;
  final bool roomSelected;
  final LibraryView? libraryView;
  final ValueChanged<LibraryView>? onLibraryView;

  const SideNavbar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.onYoruTap,
    required this.onSettingsTap,
    this.yoruSelected = false,
    this.settingsSelected = false,
    this.roomSelected = false,
    this.onRoomTap,
    this.libraryView,
    this.onLibraryView,
  });

  static const width = 260.0;
  static const copyright =
      '© 2026 ForYou Music\nCopyright, All Rights Reserved';

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      color: AppColors.surface,
      child: SafeArea(
        right: false,
        child: LayoutBuilder(
          builder: (context, c) => ScrollFade(
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight),
                child: _content(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final inLibraries = currentIndex == ShellController.libraries;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 24, 12, 20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'ForYou Music',
                  style: TextStyle(
                    color: Colors.white,
                    fontFamily: 'Inter',
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _item(
                Icons.home_rounded,
                context.l.navHome,
                selected: currentIndex == ShellController.home,
                onTap: () => onSelect(ShellController.home),
              ),
              _item(
                Icons.search_rounded,
                context.l.navSearch,
                selected: currentIndex == ShellController.search,
                onTap: () => onSelect(ShellController.search),
              ),
              _item(
                Icons.library_music_rounded,
                context.l.navLibraries,
                selected: inLibraries && libraryView == null,
                strong: inLibraries,
                trailing: Icon(
                  inLibraries
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 20,
                  color: inLibraries ? Colors.white : Colors.white38,
                ),
                onTap: () => onSelect(ShellController.libraries),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: inLibraries
                    ? Column(
                        children: [
                          for (final v in LibraryView.values)
                            _item(
                              v.icon,
                              v.label(context.l),
                              selected: libraryView == v,
                              indent: 20,
                              small: true,
                              onTap: () => onLibraryView?.call(v),
                            ),
                        ],
                      )
                    : const SizedBox(width: double.infinity),
              ),
              if (onRoomTap case final onRoomTap?)
                _item(
                  Icons.groups_outlined,
                  context.l.room,
                  selected: roomSelected,
                  onTap: onRoomTap,
                ),
              _item(
                Icons.face_unlock_outlined,
                'Yoru',
                selected: yoruSelected,
                onTap: onYoruTap,
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              Wrap(
                spacing: 4,
                runSpacing: 2,
                children: [
                  _link(
                    context.l.navSettings,
                    selected: settingsSelected,
                    onTap: onSettingsTap,
                  ),
                  _link(
                    context.l.navAboutUs,
                    selected: currentIndex == ShellController.about,
                    onTap: () => onSelect(ShellController.about),
                  ),
                  _link(
                    context.l.navLegal,
                    selected: currentIndex == ShellController.legal,
                    onTap: () => onSelect(ShellController.legal),
                  ),
                  _link(
                    context.l.navCommitment,
                    selected: currentIndex == ShellController.commitment,
                    onTap: () => onSelect(ShellController.commitment),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  copyright,
                  style: TextStyle(
                    color: Colors.white38,
                    fontFamily: 'Inter',
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _item(
    IconData icon,
    String label, {
    required bool selected,
    required VoidCallback onTap,
    bool strong = false,
    Widget? trailing,
    double indent = 0,
    bool small = false,
  }) {
    final bright = selected || strong;
    return Padding(
      padding: EdgeInsets.only(bottom: small ? 2 : 4, left: indent),
      child: Material(
        color: selected
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: small ? 8 : 10,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: small ? 18 : 22,
                  color: bright ? Colors.white : Colors.white60,
                ),
                SizedBox(width: small ? 12 : 14),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: bright ? Colors.white : Colors.white70,
                      fontFamily: 'Inter',
                      fontSize: small ? 15 : 17,
                      fontWeight: bright ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _link(
    String label, {
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white70,
            fontFamily: 'Inter',
            fontSize: 14,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
