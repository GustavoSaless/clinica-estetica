import 'package:flutter/material.dart';

import '../../core/clinic_config.dart';
import '../../core/dates.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';
import '../../data/models.dart';
import '../finance/procedure_field.dart';
import '../patients/patient_picker.dart';

/// Novo agendamento ou remarcação (quando [editing] é informado).
class AppointmentFormPage extends StatefulWidget {
  const AppointmentFormPage({
    super.key,
    this.editing,
    this.patient,
    this.initialStart,
    this.initialProcedureName,
    this.initialProcedureId,
  });

  final Appointment? editing;
  final Patient? patient;
  final DateTime? initialStart;
  final String? initialProcedureName;
  final String? initialProcedureId;

  @override
  State<AppointmentFormPage> createState() => _AppointmentFormPageState();
}

class _AppointmentFormPageState extends State<AppointmentFormPage> {
  static const _durations = [15, 20, 30, 40, 45, 60, 75, 90, 120, 150, 180, 240];

  Patient? _patient;
  String? _procedureId;
  String _procedureName = '';
  late DateTime _day;
  late TimeOfDay _time;
  int _duration = 60;
  final _notes = TextEditingController();
  bool _saving = false;
  bool _submitted = false;

  List<Appointment> _dayItems = const [];
  bool _loadingDay = true;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _patient = Patient(id: e.patientId, fullName: e.patientName);
      _procedureId = e.procedureId;
      _procedureName = e.procedureName;
      _day = dayOf(e.startsAt);
      _time = TimeOfDay.fromDateTime(e.startsAt);
      _duration = e.durationMin;
      _notes.text = e.notes ?? '';
    } else {
      _patient = widget.patient;
      _procedureId = widget.initialProcedureId;
      _procedureName = widget.initialProcedureName ?? '';
      final s = widget.initialStart ?? DateTime.now();
      _day = dayOf(s);
      _time = TimeOfDay.fromDateTime(s);
    }
    _loadDay();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  DateTime get _start => DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute);

  Future<void> _loadDay() async {
    setState(() => _loadingDay = true);
    try {
      final list = await const AppointmentsRepository().range(_day, addDays(_day, 1));
      if (!mounted) return;
      setState(() {
        _dayItems = list.where((a) => a.id != widget.editing?.id).toList();
        _loadingDay = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingDay = false);
    }
  }

  List<(DateTime, DateTime)> get _busy =>
      [for (final a in _dayItems) if (a.status.blocksTime) (a.startsAt, a.endsAt)];

  bool get _conflict {
    final s = _start, e = s.add(Duration(minutes: _duration));
    return _busy.any((b) => s.isBefore(b.$2) && e.isAfter(b.$1));
  }

  Future<void> _pickDay() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (d != null) {
      setState(() => _day = d);
      _loadDay();
    }
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t != null) setState(() => _time = t);
  }

  Future<void> _save() async {
    setState(() => _submitted = true);
    if (_patient == null || _procedureName.trim().length < 2) return;
    if (_conflict) {
      showSnack(context, 'Esse horário conflita com outro agendamento. Escolha um horário livre.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      const repo = AppointmentsRepository();
      if (_isEdit) {
        await repo.update(widget.editing!.id,
            procedureId: _procedureId, procedureName: _procedureName, startsAt: _start, durationMin: _duration, notes: _notes.text);
      } else {
        await repo.create(
            patientId: _patient!.id!,
            procedureId: _procedureId,
            procedureName: _procedureName,
            startsAt: _start,
            durationMin: _duration,
            notes: _notes.text);
      }
      if (!mounted) return;
      showSnack(context, _isEdit ? 'Agendamento remarcado.' : 'Agendamento criado.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
      _loadDay();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final slots = freeSlots(_day, _busy, _duration);
    final durations = {..._durations, _duration}.toList()..sort();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        title: Text(_isEdit ? 'Remarcar agendamento' : 'Novo agendamento'),
      ),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        ContentWidth(
          maxWidth: 720,
          child: SectionCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PatientSelectorField(
                patient: _patient,
                locked: _isEdit,
                onChanged: (p) => setState(() => _patient = p),
                error: _submitted && _patient == null ? 'Selecione ou cadastre a paciente' : null,
              ),
              const SizedBox(height: 18),
              ProcedureField(
                initialName: _procedureName,
                initialProcedureId: _procedureId,
                errorText: _submitted && _procedureName.trim().length < 2 ? 'Informe o procedimento' : null,
                onChanged: (p, name) => setState(() {
                  _procedureId = p?.id;
                  _procedureName = name;
                  if (p != null && !_isEdit) _duration = p.defaultDurationMin;
                }),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 12, runSpacing: 12, children: [
                SizedBox(
                  width: 210,
                  child: InkWell(
                    onTap: _pickDay,
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Data', suffixIcon: Icon(Icons.calendar_today_outlined, size: 20)),
                      child: Text(formatDate(_day)),
                    ),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: InkWell(
                    onTap: _pickTime,
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Horário', suffixIcon: Icon(Icons.schedule, size: 20)),
                      child: Text(_time.format(context)),
                    ),
                  ),
                ),
                SizedBox(
                  width: 170,
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('dur$_duration'),
                    initialValue: _duration,
                    decoration: const InputDecoration(labelText: 'Duração'),
                    items: [for (final d in durations) DropdownMenuItem(value: d, child: Text(fmtDuration(d)))],
                    onChanged: (v) => setState(() => _duration = v ?? 60),
                  ),
                ),
              ]),
              if (_conflict) ...[
                const SizedBox(height: 10),
                Text('Conflito: já existe agendamento entre ${fmtTime(_start)} e '
                    '${fmtTime(_start.add(Duration(minutes: _duration)))}.',
                    style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 18),
              Text('Horários livres em ${formatDate(_day)} (${fmtDuration(_duration)})',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              if (_loadingDay)
                const LinearProgressIndicator()
              else if (slots.isEmpty)
                const Text('Nenhum horário livre com essa duração neste dia.', style: TextStyle(color: AppColors.muted))
              else
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in slots)
                    ChoiceChip(
                      label: Text(fmtTime(s)),
                      selected: s.hour == _time.hour && s.minute == _time.minute,
                      onSelected: (_) => setState(() => _time = TimeOfDay.fromDateTime(s)),
                    ),
                ]),
              if (_dayItems.where((a) => a.status.blocksTime).isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Ocupado: ${_dayItems.where((a) => a.status.blocksTime).map((a) => '${fmtTime(a.startsAt)}–${fmtTime(a.endsAt)}').join(', ')}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
              const SizedBox(height: 18),
              TextField(
                controller: _notes,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Observações'),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check),
                label: Text(_isEdit ? 'Salvar novo horário' : 'Agendar'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
