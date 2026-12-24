import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/layout.dart';
import '../l10n/l10n.dart';
import 'app_glass.dart';
import 'rounded_ink.dart';
import 'faded_edges.dart';

typedef PopupAction = ({String label, VoidCallback onPressed});

typedef PopupChoice<T> = ({T value, String label, String? detail});

Future<T?> showGlassDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double width = GlassPopup.width,
}) => showDialog<T>(
  context: context,
  barrierColor: AppGlass.veil,
  builder: (context) => Dialog(
    backgroundColor: Colors.transparent,
    elevation: 0,
    insetPadding: _around(MediaQuery.sizeOf(context)),
    child: SizedBox(width: width, child: builder(context)),
  ),
);

EdgeInsets _around(Size window) => AppLayout.of(window) == AppLayout.mini
    ? const EdgeInsets.symmetric(horizontal: 40, vertical: 8)
    : EdgeInsets.all(window.shortestSide < 320 ? 8 : 24);

Future<T?> showGlassSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  elevation: 0,
  barrierColor: AppGlass.veil,
  builder: (context) {
    final mini = AppLayout.on(context) == AppLayout.mini;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        0,
        12,
        (mini ? 8 : 12) +
            math.max(
              MediaQuery.viewInsetsOf(context).bottom,
              MediaQuery.paddingOf(context).bottom,
            ),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * (mini ? 1 : 0.8),
        ),
        child: builder(context),
      ),
    );
  },
);

Future<T?> askChoice<T>(
  BuildContext context, {
  required String title,
  required List<PopupChoice<T>> choices,
  T? current,
  bool marked = true,
}) => showGlassDialog<T>(
  context,
  builder: (context) => GlassPopup(
    title: title,
    flush: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final choice in choices)
          DialogChoice(
            onPressed: () => Navigator.of(context).pop(choice.value),
            child: _ChoiceRow(
              label: choice.label,
              detail: choice.detail,
              chosen: marked ? choice.value == current : null,
            ),
          ),
      ],
    ),
  ),
);

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final ok = await showGlassDialog<bool>(
    context,
    builder: (context) => GlassPopup(
      title: title,
      primary: (
        label: action,
        onPressed: () => Navigator.of(context).pop(true),
      ),
      secondary: (
        label: context.l.cancel,
        onPressed: () => Navigator.of(context).pop(false),
      ),
      child: Text(
        body,
        style: const TextStyle(
          color: Colors.white70,
          fontFamily: 'Inter',
          fontSize: 15,
          height: 1.45,
        ),
      ),
    ),
  );
  return ok == true;
}

class GlassPopup extends StatelessWidget {
  const GlassPopup({
    super.key,
    required this.title,
    required this.child,
    this.caption,
    this.primary,
    this.secondary,
    this.sheet = false,
    this.flush = false,
    this.oneLine = false,
    this.scroll = true,
  });

  static const width = 420.0;
  static const side = 24.0;
  static const tight = 300.0;
  static const lowest = 100.0;
  static const lowText = 1.3;
  static const listEnd = 14.0;

  final String title;
  final Widget child;
  final String? caption;
  final PopupAction? primary;
  final PopupAction? secondary;
  final bool sheet;
  final bool flush;
  final bool oneLine;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final mini = AppLayout.on(context) == AppLayout.mini;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: GlassPanel(
        radius: mini ? 24 : 32,
        child: LayoutBuilder(
          builder: (context, c) {
            final low = mini && roomForText(context, 1) <= lowText;
            final room = roomForText(context, low ? lowest : tight);
            final bounded = c.maxHeight >= room && !(low && oneLine);
            final content = low
                ? _low(bounded: bounded)
                : _tall(bounded: bounded, small: mini);
            return bounded
                ? content
                : ScrollFade(child: SingleChildScrollView(child: content));
          },
        ),
      ),
    );
  }

  Widget _heading({required bool small, int? lines}) {
    final caption = this.caption;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: lines,
          overflow: lines == null ? null : TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontFamily: 'Inter',
            fontSize: small ? 18 : 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (caption != null) ...[
          SizedBox(height: small ? 0 : 2),
          Text(
            caption,
            maxLines: small ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white70,
              fontFamily: 'Inter',
              fontSize: 13,
            ),
          ),
        ],
      ],
    );
  }

  Widget _body({required bool bounded, List<Widget> above = const []}) {
    final padded = Padding(
      padding: flush
          ? EdgeInsets.only(bottom: scroll ? listEnd : 0)
          : const EdgeInsets.symmetric(horizontal: side),
      child: child,
    );
    if (!bounded) return padded;
    if (!scroll) return Flexible(child: padded);
    return Flexible(
      child: ScrollFade(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [...above, padded],
          ),
        ),
      ),
    );
  }

  Widget _tall({required bool bounded, required bool small}) {
    final primary = this.primary;
    final secondary = this.secondary;
    final pinned = flush || !scroll || !bounded;
    final top = [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: side),
        child: _heading(small: small),
      ),
      SizedBox(height: flush || small ? 6 : 14),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sheet) const _Grip() else SizedBox(height: small ? 12 : side),
        if (pinned) ...top,
        _body(bounded: bounded, above: pinned ? const [] : top),
        if (primary != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(side, 16, side, 0),
            child: _PrimaryButton(action: primary, height: 52),
          ),
        if (secondary != null)
          Center(child: _SecondaryButton(action: secondary)),
        if (!flush) SizedBox(height: secondary != null ? 10 : side),
      ],
    );
  }

  Widget _low({required bool bounded}) {
    final primary = this.primary;
    final secondary = this.secondary;
    final buttons = [
      if (secondary != null) _SecondaryButton(action: secondary),
      if (primary != null) ...[
        const SizedBox(width: 4),
        _PrimaryButton(action: primary, height: 40),
      ],
    ];
    if (oneLine) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(side, 12, 14, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading(small: true, lines: 2),
            Row(
              children: [
                Expanded(child: child),
                const SizedBox(width: 8),
                ...buttons,
              ],
            ),
          ],
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(side, buttons.isEmpty ? 16 : 10, 14, 6),
          child: Row(
            children: [
              Expanded(child: _heading(small: true, lines: 3)),
              if (buttons.isNotEmpty) const SizedBox(width: 12),
              ...buttons,
            ],
          ),
        ),
        _body(bounded: bounded),
        if (!flush) const SizedBox(height: 12),
      ],
    );
  }
}

class _Grip extends StatelessWidget {
  const _Grip();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 36,
        height: 4,
        margin: const EdgeInsets.only(top: 10, bottom: 16),
        decoration: BoxDecoration(
          color: Colors.white30,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.action, required this.height});

  final PopupAction action;
  final double height;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        shape: const StadiumBorder(),
        minimumSize: Size(64, height),
      ),
      onPressed: action.onPressed,
      child: Text(
        action.label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: height < 48 ? 14 : 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({required this.action});

  final PopupAction action;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: action.onPressed,
      child: Text(
        action.label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white70,
          fontFamily: 'Inter',
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({required this.label, this.detail, this.chosen});

  final String label;
  final String? detail;
  final bool? chosen;

  @override
  Widget build(BuildContext context) {
    final chosen = this.chosen;
    final detail = this.detail;
    return Semantics(
      checked: chosen,
      inMutuallyExclusiveGroup: chosen != null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 28),
        child: Row(
          crossAxisAlignment: detail == null
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            if (chosen != null) ...[
              Icon(
                chosen
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: chosen ? Colors.white : Colors.white70,
                size: 20,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: Colors.white,
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: chosen ?? true
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                  if (detail != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontFamily: 'Inter',
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
