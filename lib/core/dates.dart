import 'package:intl/intl.dart';

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
DateTime startOfWeek(DateTime d) => addDays(dayOf(d), -(d.weekday - DateTime.monday));
DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month);
DateTime endOfMonth(DateTime d) => DateTime(d.year, d.month + 1, 0);
bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String fmtTime(DateTime d) => DateFormat('HH:mm', 'pt_BR').format(d);
String fmtWeekdayShort(DateTime d) => _cap(DateFormat('EEE', 'pt_BR').format(d).replaceAll('.', ''));
String fmtDayLong(DateTime d) => _cap(DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(d));
String fmtDayShort(DateTime d) => _cap(DateFormat("EEE, d MMM", 'pt_BR').format(d).replaceAll('.', ''));
String fmtMonthYear(DateTime d) => _cap(DateFormat("MMMM 'de' y", 'pt_BR').format(d));
String fmtDuration(int min) => min < 60 ? '$min min' : (min % 60 == 0 ? '${min ~/ 60} h' : '${min ~/ 60} h ${min % 60} min');
