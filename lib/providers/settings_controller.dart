import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

import '../models/normalization.dart';
import '../services/haptics.dart';
import '../services/song_filter.dart';
import '../l10n/l10n.dart';
import '../desktop_windows/window_prefs.dart';

class SettingsController extends ChangeNotifier implements WindowPrefs {
  SettingsController._(this._box);

  static const boxName = 'settings';
  static const _autoUpdateKey = 'autoUpdate';
  static const _skipWelcomeKey = 'skipWelcome';
  static const _lastUpdateCheckKey = 'lastUpdateCheckMs';
  static const _smallUpdatesKey = 'smallUpdates';
  static const _skippedVersionKey = 'skippedVersion';
  static const _toldVersionKey = 'toldSmallVersion';
  static const _hapticsKey = 'haptics';
  static const _yoruMessagesKey = 'yoruMessages';
  static const _messagesPerDayKey = 'messagesPerDay';
  static const _notificationsAskedKey = 'notificationsAsked';
  static const _hideShortKey = 'hideShortSeconds';
  static const _hideSystemKey = 'hideSystemFolders';
  static const _excludedKey = 'excludedFolders';
  static const _crossfadeKey = 'crossfadeSeconds';
  static const _normalizationKey = 'normalization';
  static const _onboardedKey = 'onboarded';
  static const _tipsKey = 'tipsSeen';
  static const _lyricsTranslationKey = 'lyricsTranslation';
  static const _lyricsRomajiKey = 'lyricsRomaji';
  static const _lyricsTranslationLanguageKey = 'lyricsTranslationLanguage';
  static const _languageKey = 'language';
  static const _recentSearchesKey = 'recentSearches';
  static const _playerPanelKey = 'playerPanel';
  static const _playerPanelWidthKey = 'playerPanelWidth';
  static const _playerPanelMaxKey = 'playerPanelMax';
  static const _systemFrameKey = 'systemFrame';
  static const _playerDetachedKey = 'playerDetached';
  static const _playerOnTopKey = 'playerOnTop';
  static const _playerWindowSizeKey = 'playerWindowSize';
  static const _playerWindowPositionKey = 'playerWindowPosition';
  static const _roomNameKey = 'roomName';
  static const _roomTrimKey = 'roomTrimMs';
  static const recentSearchLimit = 10;
  static const maxCrossfade = 12;
  static const maxRoomTrim = 400;
  static const hideShortChoices = [0, 15, 30, 60];

  final Box _box;

  static Future<SettingsController> open() async {
    final settings = SettingsController._(await Hive.openBox(boxName));
    Haptics.enabled = settings.haptics;
    Language.current = Language.wordsFor(settings.language);
    return settings;
  }

  int get hideShortSeconds => _box.get(_hideShortKey, defaultValue: 30) as int;

  Future<void> setHideShortSeconds(int seconds) async {
    await _box.put(_hideShortKey, seconds);
    notifyListeners();
  }

  bool get hideSystemFolders =>
      _box.get(_hideSystemKey, defaultValue: true) as bool;

  Future<void> setHideSystemFolders(bool value) async {
    await _box.put(_hideSystemKey, value);
    notifyListeners();
  }

  List<String> get excludedFolders => List.unmodifiable(
    (_box.get(_excludedKey, defaultValue: const <String>[]) as List)
        .cast<String>(),
  );

  Future<void> excludeFolder(String path) async {
    final list = excludedFolders;
    if (list.contains(path)) return;
    await _box.put(_excludedKey, [...list, path]);
    notifyListeners();
  }

  Future<void> includeFolder(String path) async {
    await _box.put(_excludedKey, [
      for (final f in excludedFolders)
        if (f != path) f,
    ]);
    notifyListeners();
  }

  SongFilter get songFilter => SongFilter(
    minDurationMs: hideShortSeconds * 1000,
    hideSystemFolders: hideSystemFolders,
    excludedFolders: excludedFolders,
  );

  bool get yoruMessages =>
      _box.get(_yoruMessagesKey, defaultValue: true) as bool;

  Future<void> setYoruMessages(bool value) async {
    await _box.put(_yoruMessagesKey, value);
    notifyListeners();
  }

  int get messagesPerDay =>
      _box.get(_messagesPerDayKey, defaultValue: 2) as int;

  Future<void> setMessagesPerDay(int value) async {
    await _box.put(_messagesPerDayKey, value.clamp(1, 3));
    notifyListeners();
  }

  bool get notificationsAsked =>
      _box.get(_notificationsAskedKey, defaultValue: false) as bool;

  Future<void> setNotificationsAsked() =>
      _box.put(_notificationsAskedKey, true);

  int get crossfadeSeconds => _box.get(_crossfadeKey, defaultValue: 0) as int;

  Future<void> setCrossfadeSeconds(int value) async {
    await _box.put(_crossfadeKey, value.clamp(0, maxCrossfade));
    notifyListeners();
  }

  NormalizationMode get normalization =>
      NormalizationMode.named(_box.get(_normalizationKey) as String?);

  Future<void> setNormalization(NormalizationMode mode) async {
    await _box.put(_normalizationKey, mode.name);
    notifyListeners();
  }

  bool get onboarded => _box.get(_onboardedKey, defaultValue: true) as bool;

  Future<void> settleOnboarding({required bool existingUser}) async {
    if (_box.containsKey(_onboardedKey)) return;
    await _box.put(_onboardedKey, existingUser || _box.isNotEmpty);
  }

  Future<void> setOnboarded() async {
    await _box.put(_onboardedKey, true);
    notifyListeners();
  }

  final Set<String> _tipsShown = {};

  bool tipSeen(String id) =>
      _tipsShown.contains(id) ||
      (_box.get(_tipsKey, defaultValue: const <String>[]) as List).contains(id);

  Future<void> markTipSeen(String id) async {
    if (tipSeen(id)) return;
    _tipsShown.add(id);
    final seen = (_box.get(_tipsKey, defaultValue: const <String>[]) as List)
        .cast<String>();
    await _box.put(_tipsKey, [...seen, id]);
  }

  bool get haptics => _box.get(_hapticsKey, defaultValue: true) as bool;

  Future<void> setHaptics(bool value) async {
    Haptics.enabled = value;
    await _box.put(_hapticsKey, value);
    notifyListeners();
  }

  bool get lyricsTranslation =>
      _box.get(_lyricsTranslationKey, defaultValue: true) as bool;

  Future<void> setLyricsTranslation(bool value) async {
    await _box.put(_lyricsTranslationKey, value);
    notifyListeners();
  }

  String? get lyricsTranslationLanguage =>
      _box.get(_lyricsTranslationLanguageKey) as String?;

  Future<void> setLyricsTranslationLanguage(String language) async {
    await _box.put(_lyricsTranslationLanguageKey, language);
    await _box.put(_lyricsTranslationKey, true);
    notifyListeners();
  }

  bool get lyricsRomaji =>
      _box.get(_lyricsRomajiKey, defaultValue: false) as bool;

  Future<void> setLyricsRomaji(bool value) async {
    await _box.put(_lyricsRomajiKey, value);
    notifyListeners();
  }

  String get language =>
      _box.get(_languageKey, defaultValue: 'system') as String;

  Future<void> setLanguage(String code) async {
    await _box.put(_languageKey, code);
    Language.current = Language.wordsFor(code);
    notifyListeners();
  }

  bool get playerPanel =>
      _box.get(_playerPanelKey, defaultValue: false) as bool;

  double? get playerPanelWidth =>
      (_box.get(_playerPanelWidthKey) as num?)?.toDouble();

  bool get playerPanelMax =>
      _box.get(_playerPanelMaxKey, defaultValue: false) as bool;

  Future<void> setPlayerPanel({
    required bool open,
    required double? width,
    required bool max,
  }) async {
    await _box.putAll({
      _playerPanelKey: open,
      _playerPanelWidthKey: ?width,
      _playerPanelMaxKey: max,
    });
  }

  @override
  bool get systemFrame =>
      _box.get(_systemFrameKey, defaultValue: false) as bool;

  Future<void> setSystemFrame(bool value) async {
    await _box.put(_systemFrameKey, value);
    notifyListeners();
  }

  @override
  bool get playerDetached =>
      _box.get(_playerDetachedKey, defaultValue: false) as bool;

  @override
  bool get playerOnTop =>
      _box.get(_playerOnTopKey, defaultValue: false) as bool;

  @override
  Size? get playerWindowSize {
    final v = _box.get(_playerWindowSizeKey) as List?;
    if (v == null || v.length != 2) return null;
    return Size((v[0] as num).toDouble(), (v[1] as num).toDouble());
  }

  @override
  Offset? get playerWindowPosition {
    final v = _box.get(_playerWindowPositionKey) as List?;
    if (v == null || v.length != 2) return null;
    return Offset((v[0] as num).toDouble(), (v[1] as num).toDouble());
  }

  @override
  Future<void> setPlayerWindow({
    bool? detached,
    bool? onTop,
    Size? size,
    Offset? position,
  }) async {
    await _box.putAll({
      _playerDetachedKey: ?detached,
      _playerOnTopKey: ?onTop,
      if (size != null) _playerWindowSizeKey: [size.width, size.height],
      if (position != null)
        _playerWindowPositionKey: [position.dx, position.dy],
    });
    if (onTop != null) notifyListeners();
  }

  String? get roomName => _box.get(_roomNameKey) as String?;

  Future<void> setRoomName(String? name) async {
    final clean = name?.trim() ?? '';
    clean.isEmpty
        ? await _box.delete(_roomNameKey)
        : await _box.put(_roomNameKey, clean);
    notifyListeners();
  }

  int get roomTrim => (_box.get(_roomTrimKey, defaultValue: 0) as int).clamp(
    -maxRoomTrim,
    maxRoomTrim,
  );

  Future<void> setRoomTrim(int ms) async {
    await _box.put(_roomTrimKey, ms.clamp(-maxRoomTrim, maxRoomTrim));
    notifyListeners();
  }

  List<String> get recentSearches => List.unmodifiable(
    (_box.get(_recentSearchesKey, defaultValue: const <String>[]) as List)
        .cast<String>(),
  );

  Future<void> rememberSearch(String key) async {
    await _box.put(
      _recentSearchesKey,
      [
        key,
        for (final k in recentSearches)
          if (k != key) k,
      ].take(recentSearchLimit).toList(),
    );
    notifyListeners();
  }

  Future<void> forgetSearch(String key) async {
    await _box.put(_recentSearchesKey, [
      for (final k in recentSearches)
        if (k != key) k,
    ]);
    notifyListeners();
  }

  Future<void> clearSearches() async {
    await _box.delete(_recentSearchesKey);
    notifyListeners();
  }

  bool get autoUpdate => _box.get(_autoUpdateKey, defaultValue: true) as bool;

  Future<void> setAutoUpdate(bool value) async {
    await _box.put(_autoUpdateKey, value);
    notifyListeners();
  }

  bool get smallUpdates =>
      _box.get(_smallUpdatesKey, defaultValue: true) as bool;

  Future<void> setSmallUpdates(bool value) async {
    await _box.put(_smallUpdatesKey, value);
    notifyListeners();
  }

  String? get skippedVersion => _box.get(_skippedVersionKey) as String?;

  Future<void> skipVersion(String version) async {
    await _box.put(_skippedVersionKey, version);
    notifyListeners();
  }

  String? get toldSmallVersion => _box.get(_toldVersionKey) as String?;

  Future<void> setToldSmallVersion(String version) async {
    await _box.put(_toldVersionKey, version);
  }

  bool get skipWelcome =>
      _box.get(_skipWelcomeKey, defaultValue: false) as bool;

  Future<void> setSkipWelcome(bool value) async {
    await _box.put(_skipWelcomeKey, value);
    notifyListeners();
  }

  DateTime? get lastUpdateCheck {
    final ms = _box.get(_lastUpdateCheckKey) as int?;
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setLastUpdateCheck(DateTime at) async {
    await _box.put(_lastUpdateCheckKey, at.millisecondsSinceEpoch);
    notifyListeners();
  }
}
