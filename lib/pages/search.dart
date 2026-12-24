import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/layout.dart';
import '../providers/shell_controller.dart';
import '../widgets/search_view.dart';

class SearchPage extends StatelessWidget {
  const SearchPage({super.key, this.view});

  final Key? view;

  @override
  Widget build(BuildContext context) {
    final active = context.select<ShellController, bool>((s) => s.searching);
    final mini = AppLayout.on(context) == AppLayout.mini;
    final side = mini ? 24.0 : 32.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        side,
        MediaQuery.paddingOf(context).top + (mini ? 6 : 0),
        side,
        MediaQuery.paddingOf(context).bottom,
      ),
      child: SearchView(key: view, active: active),
    );
  }
}
