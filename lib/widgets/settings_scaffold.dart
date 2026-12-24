import 'package:flutter/material.dart';
import 'package:foryou_music/app/layout.dart';
import 'package:foryou_music/app/theme.dart';
import 'package:foryou_music/widgets/mini_shell.dart';
import 'package:foryou_music/widgets/top_navbar.dart';
import 'faded_edges.dart';

class SettingsScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final RailSpot spot;

  const SettingsScaffold({
    super.key,
    required this.title,
    required this.children,
    this.spot = RailSpot.more,
  });

  @override
  Widget build(BuildContext context) {
    return MiniShell(
      spot: spot,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          toolbarHeight: AppLayout.on(context) == AppLayout.mini
              ? GlassTopBar.miniHeight
              : null,
          title: Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        body: ScrollFade(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: children,
          ),
        ),
      ),
    );
  }
}
