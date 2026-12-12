import 'package:flutter/material.dart';

import '../../core/clinic_config.dart';
import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';
import 'appointment_form_page.dart';
import 'appointment_sheet.dart';

enum AgendaMode { day, week }

/// Agenda: calendário do mês ao lado (ou acima, no celular) e o dia
/// escolhido numa grade de horários. Horários livres são tocáveis.
class AgendaPage extends StatefulWidget {
  const AgendaPage({super.key});

  @override
  State<AgendaPage> createState() => AgendaPageState();
}

class AgendaPageState extends State<AgendaPage> {
  static const _hourPx = 64.0;

  AgendaMode _mode = AgendaMode.day;
  DateTime _selected = dayOf(DateTime.now());
  DateTime _month = startOfMonth(DateTime.now());
  List<Appointment> _items = const [];
  bool _loading = true;
  Object? _error;
  int _req = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  /// Carrega a grade inteira do mês exibido (semanas completas) e a semana
  /// do dia selecionado, que pode cair fora do mês exibido.
  (DateTime, DateTime) get _range {
    final gridFrom = startOfWeek(_month);
    final gridTo = addDays(startOfWeek(endOfMonth(_month)), 7);
    final weekFrom = startOfWeek(_selected);
    final weekTo = addDays(weekFrom, 7);
    return (
      weekFrom.isBefore(gridFrom) ? weekFrom : gridFrom,
      weekTo.isAfter(gridTo) ? weekTo : gridTo,
    );
  }

  Future<void> reload() async {
    final id = ++_req;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (from, to) = _range;
      final res = await const AppointmentsRepository().range(from, to);
      if (!mounted || id != _req) return;
      setState(() {
        _items = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || id != _req) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _select(DateTime d) {
    final month = startOfMonth(d);
    final monthChanged = month != _month;
    setState(() {
      _selected = dayOf(d);
      _month = month;
    });
    if (monthChanged || !_inLoadedRange(d)) reload();
  }

  bool _inLoadedRange(DateTime d) {
    final (from, to) = _range;
    return !d.isBefore(from) && d.isBefore(to);
  }

  void _shiftMonth(int dir) {
    setState(() => _month = DateTime(_month.year, _month.month + dir));
    reload();
  }

  void _shiftDay(int dir) => _select(addDays(_selected, _mode == AgendaMode.day ? dir : 7 * dir));

  Future<void> _new({DateTime? start}) async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AppointmentFormPage(initialStart: start ?? _defaultStart())),
    );
    if (ok == true) reload();
  }

  DateTime _defaultStart() {
    final now = DateTime.now();
    if (sameDay(_selected, now)) {
      final m = ((now.minute ~/ 30) + 1) * 30;
      return DateTime(now.year, now.month, now.day, now.hour).add(Duration(minutes: m));
    }
    return DateTime(_selected.year, _selected.month, _selected.day, ClinicHours.openHour);
  }

  Future<void> _open(Appointment a) async {
    if (await showAppointmentSheet(context, a)) reload();
  }

  List<Appointment> _on(DateTime d) =>
      _items.where((a) => sameDay(a.startsAt, d)).toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
        children: [
          ContentWidth(
            maxWidth: 1240,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('Agenda', style: heading(28))),
                FilledButton.icon(onPressed: _new, icon: const Icon(Icons.add), label: const Text('Novo agendamento')),
              ]),
              const SizedBox(height: 16),
              if (_error != null && _items.isEmpty)
                ErrorView(error: _error!, onRetry: reload)
              else
                LayoutBuilder(builder: (context, c) {
                  final calendar = _calendarCard();
                  final panel = _dayPanel();
                  if (c.maxWidth < 860) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [calendar, const SizedBox(height: 16), panel]);
                  }
                  return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 340, child: calendar),
                    const SizedBox(width: 16),
                    Expanded(child: panel),
                  ]);
                }),
            ]),
          ),
        ],
      ),
    );
  }

  // ---------------- calendário ----------------
  Widget _calendarCard() {
    final from = startOfWeek(_month);
    final to = addDays(startOfWeek(endOfMonth(_month)), 7);
    final days = <DateTime>[];
    for (var d = from; d.isBefore(to); d = addDays(d, 1)) {
      days.add(d);
    }
    const names = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconButton.outlined(tooltip: 'Mês anterior', onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_left)),
          Expanded(child: Text(fmtMonthYear(_month), textAlign: TextAlign.center, style: heading(19))),
          IconButton.outlined(tooltip: 'Próximo mês', onPressed: () => _shiftMonth(1), icon: const Icon(Icons.chevron_right)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          for (final n in names)
            Expanded(child: Text(n, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontSize: 12))),
        ]),
        const SizedBox(height: 4),
        for (var w = 0; w < days.length ~/ 7; w++)
          Row(children: [
            for (final d in days.sublist(w * 7, w * 7 + 7)) Expanded(child: _calendarDay(d)),
          ]),
        if (_loading) const Padding(padding: EdgeInsets.only(top: 6), child: LinearProgressIndicator(minHeight: 2)),
        const SizedBox(height: 6),
        TextButton(onPressed: () => _select(DateTime.now()), child: const Text('Ir para hoje')),
        const SizedBox(height: 4),
        Wrap(spacing: 6, runSpacing: 6, children: [for (final s in AppointmentStatus.values) AppointmentStatusChip(s)]),
      ]),
    );
  }

  Widget _calendarDay(DateTime d) {
    final selected = sameDay(d, _selected);
    final today = sameDay(d, DateTime.now());
    final inMonth = d.month == _month.month;
    final list = _on(d).where((a) => a.status.blocksTime).toList();
    final fg = selected ? Colors.white : (inMonth ? (today ? AppColors.primary : AppColors.ink) : const Color(0xFFC9C0BD));
    return Padding(
      padding: const EdgeInsets.all(1.5),
      child: AspectRatio(
        aspectRatio: 1,
        child: Material(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _select(d),
            child: Semantics(
              selected: selected,
              label: '${fmtDayLong(d)}${list.isEmpty ? '' : ', ${list.length} agendamento${list.length > 1 ? 's' : ''}'}',
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('${d.day}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: fg,
                      decoration: today && !selected ? TextDecoration.underline : null,
                      decorationColor: AppColors.primary,
                    )),
                const SizedBox(height: 3),
                SizedBox(
                  height: 6,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (final a in list.take(3))
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: selected ? Colors.white : appointmentColors(a.status).$2,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  // ---------------- painel do dia / semana ----------------
  Widget _dayPanel() {
    final count = _on(_selected).where((a) => a.status.blocksTime).length;
    final ws = startOfWeek(_selected);
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton.outlined(tooltip: 'Anterior', onPressed: () => _shiftDay(-1), icon: const Icon(Icons.chevron_left)),
              const SizedBox(width: 6),
              IconButton.outlined(tooltip: 'Próximo', onPressed: () => _shiftDay(1), icon: const Icon(Icons.chevron_right)),
              const SizedBox(width: 10),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_mode == AgendaMode.day ? fmtDayLong(_selected) : '${fmtDayShort(ws)} – ${fmtDayShort(addDays(ws, 6))}',
                      style: heading(20)),
                  if (_mode == AgendaMode.day)
                    Text(
                      '${count == 0 ? 'Nenhum agendamento' : '$count agendamento${count > 1 ? 's' : ''}'}'
                      '${sameDay(_selected, DateTime.now()) ? ' · hoje' : ''}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                ]),
              ),
            ]),
            SegmentedButton<AgendaMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: AgendaMode.day, label: Text('Dia')),
                ButtonSegment(value: AgendaMode.week, label: Text('Semana')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_mode == AgendaMode.day) ...[
          const Text('Toque num horário livre para agendar.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
          const SizedBox(height: 12),
          _timeGrid(),
          ..._cancelledList(),
        ] else
          _weekView(),
      ]),
    );
  }

  Widget _timeGrid() {
    const h0 = ClinicHours.openHour, h1 = ClinicHours.closeHour;
    final list = _on(_selected);
    final active = list.where((a) => a.status.blocksTime).toList();
    final now = DateTime.now();
    double y(DateTime t) => ((t.hour + t.minute / 60) - h0) * _hourPx;

    final slots = <DateTime>[];
    for (var m = h0 * 60; m < h1 * 60; m += ClinicHours.slotMinutes) {
      final t = DateTime(_selected.year, _selected.month, _selected.day, m ~/ 60, m % 60);
      final e = t.add(const Duration(minutes: ClinicHours.slotMinutes));
      if (t.isBefore(now)) continue;
      if (active.any((a) => t.isBefore(a.endsAt) && e.isAfter(a.startsAt))) continue;
      slots.add(t);
    }

    return SizedBox(
      height: (h1 - h0) * _hourPx + 10,
      child: Stack(clipBehavior: Clip.none, children: [
        for (var h = h0; h <= h1; h++)
          Positioned(
            top: (h - h0) * _hourPx,
            left: 0,
            right: 0,
            child: Row(children: [
              SizedBox(
                width: 48,
                child: Transform.translate(
                  offset: const Offset(0, -8),
                  child: Text('${h.toString().padLeft(2, '0')}:00',
                      style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                ),
              ),
              const Expanded(child: Divider(height: 1)),
            ]),
          ),
        for (final t in slots)
          Positioned(
            top: y(t),
            left: 56,
            right: 4,
            height: _hourPx / 2,
            child: Tooltip(
              message: 'Agendar às ${fmtTime(t)}',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                hoverColor: AppColors.primarySoft,
                onTap: () => _new(start: t),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Text('+ ${fmtTime(t)}',
                        style: const TextStyle(color: Color(0xFFCFC4C1), fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ),
          ),
        for (final a in active)
          Positioned(
            top: y(a.startsAt).clamp(0.0, double.infinity),
            left: 56,
            right: 4,
            height: (a.durationMin / 60 * _hourPx - 3).clamp(28.0, double.infinity),
            child: _eventBlock(a),
          ),
        if (sameDay(_selected, now) && now.hour >= h0 && now.hour < h1)
          Positioned(
            top: y(now),
            left: 50,
            right: 0,
            child: IgnorePointer(
              child: Row(children: [
                Container(width: 10, height: 10, decoration: const BoxDecoration(color: AppColors.danger, shape: BoxShape.circle)),
                Expanded(child: Container(height: 2, color: AppColors.danger)),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _eventBlock(Appointment a) {
    final (bg, fg) = appointmentColors(a.status);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(a),
        child: Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: fg, width: 4))),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          alignment: Alignment.topLeft,
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '${fmtTime(a.startsAt)}–${fmtTime(a.endsAt)}  ', style: TextStyle(color: fg, fontWeight: FontWeight.w700)),
              TextSpan(text: a.patientName, style: const TextStyle(fontWeight: FontWeight.w600)),
              TextSpan(text: ' · ${a.procedureName}', style: const TextStyle(color: AppColors.muted)),
            ]),
            style: const TextStyle(fontSize: 13.5),
            overflow: TextOverflow.ellipsis,
            maxLines: a.durationMin >= 60 ? 3 : 1,
          ),
        ),
      ),
    );
  }

  List<Widget> _cancelledList() {
    final off = _on(_selected).where((a) => !a.status.blocksTime).toList();
    if (off.isEmpty) return const [];
    return [
      const SizedBox(height: 14),
      const Text('Cancelados e faltas', style: TextStyle(color: AppColors.muted, fontSize: 13)),
      const SizedBox(height: 6),
      for (final a in off) Padding(padding: const EdgeInsets.only(bottom: 8), child: AppointmentTile(a, onTap: () => _open(a))),
    ];
  }

  Widget _weekView() {
    final start = startOfWeek(_selected);
    final days = [for (var i = 0; i < 7; i++) addDays(start, i)];
    Widget header(DateTime d) {
      final sel = sameDay(d, _selected);
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          _select(d);
          setState(() => _mode = AgendaMode.day);
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: sel ? AppColors.primarySoft : null, borderRadius: BorderRadius.circular(10)),
          child: Text('${fmtWeekdayShort(d)} ${d.day}',
              style: TextStyle(fontWeight: FontWeight.w700, color: sel ? AppColors.primary : AppColors.ink)),
        ),
      );
    }

    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 700) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final d in days)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  header(d),
                  const SizedBox(height: 6),
                  for (final a in _on(d))
                    Padding(padding: const EdgeInsets.only(bottom: 6), child: AppointmentTile(a, compact: true, onTap: () => _open(a))),
                ]),
              ),
            ),
        ]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final d in days) ...[
          header(d),
          const SizedBox(height: 6),
          if (_on(d).isEmpty)
            const Padding(
                padding: EdgeInsets.only(left: 10, bottom: 10),
                child: Text('Livre', style: TextStyle(color: AppColors.muted, fontSize: 13)))
          else
            for (final a in _on(d))
              Padding(padding: const EdgeInsets.only(bottom: 6), child: AppointmentTile(a, onTap: () => _open(a))),
          const SizedBox(height: 6),
        ],
      ]);
    });
  }
}

class AppointmentTile extends StatelessWidget {
  const AppointmentTile(this.a, {super.key, this.onTap, this.compact = false, this.showDate = false});
  final Appointment a;
  final VoidCallback? onTap;
  final bool compact;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = appointmentColors(a.status);
    final dim = !a.status.blocksTime;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 4, color: fg),
            Expanded(
              child: Padding(
                padding: EdgeInsets.all(compact ? 8 : 12),
                child: compact
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(fmtTime(a.startsAt), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: fg)),
                        Text(a.patientName, maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600,
                                decoration: dim ? TextDecoration.lineThrough : null)),
                        Text(a.procedureName, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                      ])
                    : Row(children: [
                        SizedBox(
                          width: 64,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (showDate) Text(fmtDayShort(a.startsAt), style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                            Text(fmtTime(a.startsAt), style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(fmtTime(a.endsAt), style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                          ]),
                        ),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(a.patientName,
                                style: TextStyle(fontWeight: FontWeight.w600,
                                    decoration: dim ? TextDecoration.lineThrough : null)),
                            Text('${a.procedureName} · ${fmtDuration(a.durationMin)}',
                                style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                          ]),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
                          child: Text(a.status.label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                      ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
