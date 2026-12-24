import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/layout.dart';
import '../app/theme.dart';
import '../l10n/l10n.dart';
import '../pages/music_player.dart';
import '../pages/room.dart';
import '../providers/player_controller.dart';
import '../providers/shell_controller.dart';
import 'bottom_navbar.dart';
import 'context_menu.dart';
import 'player_morph.dart';
import 'shell_pages.dart';

enum RailSpot {
  home,
  search,
  libraries,
  yoru,
  more;

  static RailSpot of(ShellController shell) => shell.searchOpen
      ? search
      : switch (shell.index) {
          ShellController.home => home,
          ShellController.search => search,
          ShellController.libraries => libraries,
          _ => more,
        };
}

class MiniShell extends StatelessWidget {
  const MiniShell({super.key, this.spot, required this.child});

  final RailSpot? spot;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mini = AppLayout.on(context) == AppLayout.mini;
    return ColoredBox(
      color: AppColors.background,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mini) MiniRail(key: const ValueKey('rail'), spot: spot),
          Expanded(
            key: const ValueKey('page'),
            child: Padding(
              padding: EdgeInsets.only(
                right: mini ? MediaQuery.paddingOf(context).right : 0,
              ),
              child: MediaQuery.removePadding(
                context: context,
                removeLeft: mini,
                removeRight: mini,
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MiniRail extends StatelessWidget {
  const MiniRail({super.key, this.spot});

  static const width = 84.0;
  static const itemHeight = 54.0;
  static const heroTag = 'side-rail';

  final RailSpot? spot;

  void _tab(BuildContext context, void Function(ShellController) action) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    action(context.read<ShellController>());
  }

  void _page(BuildContext context, ShellPage page) {
    if (page == ShellPage.room) return RoomPage.open(context);
    Navigator.of(
      context,
    ).pushAndRemoveUntil(page.route(), (route) => route.isFirst);
  }

  void _more(BuildContext context) {
    final box = context.findRenderObject()! as RenderBox;
    showContextMenu(
      context,
      box.localToGlobal(box.size.topCenter(Offset.zero)),
      [
        for (final page in ShellPage.menu)
          MenuAction(
            page.label(context.l),
            page.icon,
            () => _page(context, page),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final at = spot ?? context.select<ShellController, RailSpot>(RailSpot.of);
    final l = context.l;
    Widget item(RailSpot spot, IconData icon, String label, VoidCallback tap) =>
        _RailItem(icon: icon, label: label, selected: at == spot, onTap: tap);
    final top = [
      for (final (i, d) in BottomNavbar.destinations.indexed)
        item(
          RailSpot.values[i],
          d.icon,
          d.label(l),
          () => _tab(
            context,
            (s) => i == ShellController.search ? s.openSearch() : s.select(i),
          ),
        ),
      item(RailSpot.yoru, ShellPage.yoru.icon, ShellPage.yoru.label(l), () {
        if (at != RailSpot.yoru) _page(context, ShellPage.yoru);
      }),
    ];

    return Hero(
      tag: heroTag,
      child: Material(
        color: AppColors.surface,
        child: SafeArea(
          right: false,
          child: SizedBox(
            width: width,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.15,
              child: LayoutBuilder(
                builder: (context, c) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: c.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(children: top),
                          Builder(
                            builder: (context) => item(
                              RailSpot.more,
                              Icons.more_vert_rounded,
                              l.more,
                              () => _more(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  static const _radius = BorderRadius.all(Radius.circular(14));

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : Colors.white60;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: _radius,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: double.infinity,
          height: MiniRail.itemHeight,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: selected ? 0.14 : 0),
            borderRadius: _radius,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: color,
                    fontFamily: 'Inter',
                    fontSize: 11,
                    height: 1.1,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MiniPill extends StatelessWidget {
  const MiniPill({super.key});

  static const side = 16.0;
  static const gap = 10.0;

  static double _below(BuildContext context) =>
      math.max(gap, MediaQuery.viewPaddingOf(context).bottom + 4);

  static double extent(BuildContext context, {required bool hasSong}) => hasSong
      ? _below(context) + PlayerPill.miniHeight
      : MediaQuery.viewPaddingOf(context).bottom;

  static Widget _pill(BuildContext context, {bool bare = false}) => PlayerPill(
    mini: true,
    bare: bare,
    onOpen: (view) => MusicPlayerPage.open(context, view: view),
  );

  @override
  Widget build(BuildContext context) {
    final hasSong = context.select<PlayerController, bool>((p) => p.hasSong);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        side,
        0,
        side,
        extent(context, hasSong: hasSong) -
            (hasSong ? PlayerPill.miniHeight : 0),
      ),
      child: Hero(
        tag: BottomNavbar.heroTag,
        flightShuttleBuilder: BottomNavbar.shuttle,
        child: Material(
          type: MaterialType.transparency,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: DockReveal(
              child: !hasSong
                  ? null
                  : Center(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: PlayerPill.maxWidth,
                        ),
                        child: DockPill(
                          page: (key) => MusicPlayerPage(key: key),
                          copy: _pill(context, bare: true),
                          child: _pill(context),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
