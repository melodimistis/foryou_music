import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';

class RoomKeeper {
  RoomKeeper({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName) {
    if (active) _channel.setMethodCallHandler(_hear);
  }

  static const channelName = 'foryou/room';

  final MethodChannel _channel;

  bool get active => Platform.isAndroid;

  void Function()? onLeave;
  void Function()? onShow;
  void Function(int knock, bool yes)? onAnswer;

  Future<Object?> _hear(MethodCall call) async {
    switch (call.method) {
      case 'leave':
        onLeave?.call();
      case 'show':
        onShow?.call();
      case 'answer':
        final args = call.arguments;
        if (args is! Map) return null;
        final knock = args['knock'];
        if (knock is int) onAnswer?.call(knock, args['yes'] == true);
    }
    return null;
  }

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    if (!active) return null;
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<String> deviceName() async {
    final name = active ? await _call<String>('deviceName') : null;
    if (name != null && name.trim().isNotEmpty) return name.trim();
    final host = Platform.localHostname;
    return host.isEmpty || host == 'localhost' ? 'ForYou' : host;
  }

  Future<void> listen(bool on) => _call<void>('listen', {'on': on});

  Future<void> stay(String title, String text, {bool open = false}) {
    final l = Language.current;
    return _call<void>('stay', {
      'title': title,
      'text': text,
      'open': open,
      'leave': open ? l.roomClose : l.roomLeave,
      'channel': l.room,
    });
  }

  Future<void> rest() => _call<void>('rest');

  Future<void> knock(int id, String title, String text) {
    final l = Language.current;
    return _call<void>('knock', {
      'knock': id,
      'title': title,
      'text': text,
      'yes': l.roomAccept,
      'no': l.roomRefuse,
      'channel': l.roomKnockChannel,
    });
  }

  Future<void> answered(int id) => _call<void>('answered', {'knock': id});
}
