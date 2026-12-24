import 'package:flutter/material.dart';

import '../services/haptics.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'app_glass.dart';
import 'faded_edges.dart';

class FastScrollList extends StatefulWidget {
  const FastScrollList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.labelOf,
    this.padding,
    this.prototypeItem,
    this.under = 0,
  });

  static const minItems = 30;
  static const stripWidth = 28.0;

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final String Function(int index) labelOf;
  final EdgeInsetsGeometry? padding;
  final Widget? prototypeItem;
  final double under;

  static String letterOf(String text) {
    final t = text.trim();
    if (t.isEmpty) return '#';
    final c = t.characters.first.toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(c) ? c : '#';
  }

  @override
  State<FastScrollList> createState() => _FastScrollListState();
}

class _FastScrollListState extends State<FastScrollList> {
  final _controller = ScrollController();
  double? _dragY;
  String _letter = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _jump(double y, double height) {
    if (!_controller.hasClients || widget.itemCount == 0) return;
    final f = (y / height).clamp(0.0, 1.0);
    final max = _controller.position.maxScrollExtent;
    _controller.jumpTo(f * max);
    final index = (f * (widget.itemCount - 1)).round();
    final letter = FastScrollList.letterOf(widget.labelOf(index));
    if (letter != _letter) Haptics.tick();
    setState(() {
      _dragY = y.clamp(0.0, height);
      _letter = letter;
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = ScrollFade(
      under: widget.under,
      child: ListView.builder(
        controller: _controller,
        padding: widget.padding,
        itemCount: widget.itemCount,
        itemBuilder: widget.itemBuilder,
        prototypeItem: widget.prototypeItem,
      ),
    );
    if (widget.itemCount <= FastScrollList.minItems) return list;

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        return Stack(
          children: [
            RawScrollbar(
              controller: _controller,
              thumbColor: Colors.white38,
              radius: const Radius.circular(3),
              thickness: _dragY == null ? 4 : 6,
              thumbVisibility: _dragY != null,
              child: list,
            ),
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: FastScrollList.stripWidth,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragStart: (d) => _jump(d.localPosition.dy, height),
                onVerticalDragUpdate: (d) => _jump(d.localPosition.dy, height),
                onVerticalDragEnd: (_) => setState(() => _dragY = null),
                onVerticalDragCancel: () => setState(() => _dragY = null),
              ),
            ),
            if (_dragY != null)
              Positioned(
                right: FastScrollList.stripWidth + 12,
                top: (_dragY! - 28).clamp(0.0, height - 56),
                child: _LetterBubble(letter: _letter),
              ),
          ],
        );
      },
    );
  }
}

class _LetterBubble extends StatelessWidget {
  const _LetterBubble({required this.letter});

  final String letter;

  @override
  Widget build(BuildContext context) {
    return AppGlass.surface(
      shape: const LiquidOval(),
      child: Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white24),
        ),
        child: Text(
          letter,
          style: const TextStyle(
            color: Colors.white,
            fontFamily: 'Inter',
            fontSize: 24,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
