import '../l10n/l10n.dart';

String formatDuration(int ms) {
  if (ms <= 0) return '';
  final d = Duration(milliseconds: ms);
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  if (d.inHours > 0) {
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    return '${d.inHours}:$m:$s';
  }
  return '${d.inMinutes}:$s';
}

String joinNatural(List<String> items, [AppLocalizations? words]) {
  final l = words ?? Language.current;
  if (items.length <= 1) return items.join();
  return '${items.sublist(0, items.length - 1).join(l.listComma)}'
      '${l.listAnd}${items.last}';
}

String artistOrUnknown(String artist, [AppLocalizations? words]) =>
    artist.trim().isEmpty ? (words ?? Language.current).unknownArtist : artist;

String formatClock(Duration d) {
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '${d.inMinutes}:$s';
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value < 10 ? 1 : 0)} ${units[unit]}';
}

String formatLength(int ms, [AppLocalizations? words]) {
  final l = words ?? Language.current;
  if (ms <= 0) return '';
  final d = Duration(milliseconds: ms);
  final hours = d.inHours;
  final minutes = d.inMinutes % 60;
  if (hours == 0) {
    return d.inMinutes == 0 ? l.lengthUnderMinute : l.lengthMinutes(minutes);
  }
  if (minutes == 0) return l.lengthHours(hours);
  return '${l.lengthHours(hours)} ${l.lengthMinutes(minutes)}';
}
