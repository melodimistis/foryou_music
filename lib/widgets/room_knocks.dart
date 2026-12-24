import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../pages/room.dart';
import '../providers/room_controller.dart';
import '../services/haptics.dart';
import '../services/room/session.dart';
import '../services/room/wire.dart';
import 'glass_popup.dart';

class RoomKnocks extends StatefulWidget {
  const RoomKnocks({super.key, required this.child});

  final Widget child;

  @override
  State<RoomKnocks> createState() => _RoomKnocksState();
}

class _RoomKnocksState extends State<RoomKnocks> {
  RoomController? _room;
  late final AppLifecycleListener _life;
  final _asked = <int>{};
  bool _asking = false;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _room = context.read<RoomController?>()?..addListener(_look);
    _room?.keeper.onShow = _show;
    _life = AppLifecycleListener(onExitRequested: _farewell);
    _look();
  }

  @override
  void dispose() {
    _room?.removeListener(_look);
    if (_room?.keeper.onShow == _show) _room?.keeper.onShow = null;
    _life.dispose();
    super.dispose();
  }

  Future<AppExitResponse> _farewell() async {
    await _room?.leave().timeout(RoomLink.farewell, onTimeout: () {});
    return AppExitResponse.exit;
  }

  void _show() {
    if (_shown || _room?.phase == RoomPhase.outside) return;
    RoomPage.open(context);
  }

  void _look() {
    final room = _room;
    if (room == null || _asking) return;
    if (!room.inside) return _asked.clear();
    for (final knock in room.knocks) {
      if (!_asked.add(knock.id)) continue;
      _asking = true;
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _ask(room, knock))
        ..ensureVisualUpdate();
      return;
    }
  }

  Future<void> _ask(RoomController room, Knock knock) async {
    if (!mounted) return;
    if (room.knocks.any((k) => k.id == knock.id)) {
      Haptics.menu();
      _shown = true;
      final yes = await showGlassDialog<bool>(
        context,
        builder: (_) => _KnockPopup(knock: knock),
      );
      _shown = false;
      if (yes != null) room.answer(knock.id, yes);
    }
    _asking = false;
    if (mounted) _look();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _KnockPopup extends StatefulWidget {
  const _KnockPopup({required this.knock});

  final Knock knock;

  @override
  State<_KnockPopup> createState() => _KnockPopupState();
}

class _KnockPopupState extends State<_KnockPopup> {
  late final RoomController _room = context.read<RoomController>();
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    _room.addListener(_check);
  }

  @override
  void dispose() {
    _room.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (_gone || _room.knocks.any((k) => k.id == widget.knock.id)) return;
    _gone = true;
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  void _answer(bool yes) {
    if (_gone) return;
    _gone = true;
    Navigator.of(context).pop(yes);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final name = widget.knock.name;
    return GlassPopup(
      title: l.roomKnock(name),
      primary: (label: l.roomAccept, onPressed: () => _answer(true)),
      secondary: (label: l.roomRefuse, onPressed: () => _answer(false)),
      child: Text(
        l.roomKnockBody(name),
        style: const TextStyle(
          color: Colors.white70,
          fontFamily: 'Inter',
          fontSize: 15,
          height: 1.45,
        ),
      ),
    );
  }
}
