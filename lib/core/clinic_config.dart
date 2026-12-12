/// Horário de funcionamento usado para mostrar horários livres na agenda.
class ClinicHours {
  static const openHour = 8;
  static const closeHour = 20;
  static const slotMinutes = 30;
}

/// Calcula horários livres do dia com duração mínima [durationMin].
/// [busy] = intervalos ocupados (início, fim).
List<DateTime> freeSlots(DateTime day, List<(DateTime, DateTime)> busy, int durationMin, {DateTime? now}) {
  final open = DateTime(day.year, day.month, day.day, ClinicHours.openHour);
  final close = DateTime(day.year, day.month, day.day, ClinicHours.closeHour);
  final out = <DateTime>[];
  final current = now ?? DateTime.now();
  for (var t = open;
      !t.add(Duration(minutes: durationMin)).isAfter(close);
      t = t.add(const Duration(minutes: ClinicHours.slotMinutes))) {
    final end = t.add(Duration(minutes: durationMin));
    if (t.isBefore(current)) continue;
    final clash = busy.any((b) => t.isBefore(b.$2) && end.isAfter(b.$1));
    if (!clash) out.add(t);
  }
  return out;
}
