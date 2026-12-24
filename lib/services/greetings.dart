import 'dart:math';

import '../l10n/l10n.dart';

enum DayPart { morning, afternoon, evening, night }

class Greetings {
  Greetings._();

  static Map<DayPart, List<String>> get lines => linesIn(Language.english);

  static Map<DayPart, List<String>> linesIn(AppLocalizations l) => {
    DayPart.morning: phraseList(l.greetMorning),
    DayPart.afternoon: phraseList(l.greetAfternoon),
    DayPart.evening: phraseList(l.greetEvening),
    DayPart.night: phraseList(l.greetNight),
  };

  static DayPart partOf(DateTime time) {
    final h = time.hour;
    if (h >= 5 && h < 11) return DayPart.morning;
    if (h >= 11 && h < 15) return DayPart.afternoon;
    if (h >= 15 && h < 18) return DayPart.evening;
    return DayPart.night;
  }

  static String random({
    DateTime? now,
    Random? random,
    AppLocalizations? words,
  }) {
    final options = linesIn(
      words ?? Language.current,
    )[partOf(now ?? DateTime.now())]!;
    return options[(random ?? Random()).nextInt(options.length)];
  }
}
