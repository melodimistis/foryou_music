import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

enum NoticeKind { island, update }

class Notice {
  const Notice({
    required this.id,
    required this.kind,
    required this.message,
    this.title,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.dismissLabel,
    this.onDismiss,
    this.progress,
    this.duration = const Duration(seconds: 3),
    this.lines = 2,
  });

  final int id;
  final NoticeKind kind;
  final String message;
  final String? title;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? dismissLabel;
  final VoidCallback? onDismiss;
  final ValueListenable<double>? progress;
  final Duration duration;
  final int lines;
}

class NoticeController extends ChangeNotifier {
  Notice? _current;
  int _seq = 0;

  Notice? get current => _current;

  Notice show(
    String message, {
    IconData? icon,
    String? actionLabel,
    VoidCallback? onAction,
    ValueListenable<double>? progress,
    Duration duration = const Duration(seconds: 3),
    int lines = 2,
  }) => _put(
    Notice(
      id: ++_seq,
      kind: NoticeKind.island,
      message: message,
      icon: icon,
      actionLabel: actionLabel,
      onAction: onAction,
      progress: progress,
      duration: duration,
      lines: lines,
    ),
  );

  Notice showUpdate({
    required String title,
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
    String? dismissLabel,
    VoidCallback? onDismiss,
  }) => _put(
    Notice(
      id: ++_seq,
      kind: NoticeKind.update,
      title: title,
      message: message,
      icon: Icons.system_update_alt_rounded,
      actionLabel: actionLabel,
      onAction: onAction,
      dismissLabel: dismissLabel,
      onDismiss: onDismiss,
    ),
  );

  Notice _put(Notice n) {
    _current = n;
    notifyListeners();
    return n;
  }

  void dismiss(int id) {
    if (_current?.id != id) return;
    _current = null;
    notifyListeners();
  }
}
