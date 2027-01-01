import 'dart:io';

const _mark = 'foryou_test_';

Directory tempDir(String prefix) {
  final ram = Directory('/dev/shm');
  if (!ram.existsSync()) return Directory.systemTemp.createTempSync(prefix);
  _clearAbandoned(ram);
  return ram.createTempSync('$_mark${pid}_$prefix');
}

void _clearAbandoned(Directory ram) {
  for (final entry in ram.listSync(followLinks: false)) {
    final name = entry.path.split('/').last;
    if (entry is! Directory || !name.startsWith(_mark)) continue;
    final owner = int.tryParse(name.substring(_mark.length).split('_').first);
    if (owner == null || Directory('/proc/$owner').existsSync()) continue;
    try {
      entry.deleteSync(recursive: true);
    } on FileSystemException {
      continue;
    }
  }
}
