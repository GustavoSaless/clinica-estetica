import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';
import '../../data/models.dart';
import '../patients/navigation.dart';
import '../sessions/session_detail_page.dart';
import '../sessions/session_form_page.dart';
import 'appointment_form_page.dart';

/// Detalhes e ações de um agendamento. Retorna true se algo mudou.
Future<bool> showAppointmentSheet(BuildContext context, Appointment a) async {
  final changed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AppointmentSheet(a),
  );
  return changed ?? false;
}

class _AppointmentSheet extends StatefulWidget {
  const _AppointmentSheet(this.a);
  final Appointment a;

  @override
  State<_AppointmentSheet> createState() => _AppointmentSheetState();
}

class _AppointmentSheetState extends State<_AppointmentSheet> {
  bool _busy = false;

  Appointment get a => widget.a;

  Future<void> _status(AppointmentStatus s, {String? confirm}) async {
    if (confirm != null) {
      final ok = await confirmDialog(context, title: s.label, message: confirm, confirmLabel: 'Confirmar');
      if (!ok) return;
    }
    setState(() => _busy = true);
    try {
      await const AppointmentsRepository().setStatus(a.id, s);
      if (!mounted) return;
      showSnack(context, 'Agendamento: ${s.label.toLowerCase()}.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        showSnack(context, friendlyError(e), error: true);
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _reschedule() async {
    final nav = Navigator.of(context);
    final ok = await nav.push<bool>(MaterialPageRoute(builder: (_) => AppointmentFormPage(editing: a)));
    if (ok == true && mounted) nav.pop(true);
  }

  Future<void> _bookAgain() async {
    final nav = Navigator.of(context);
    final ok = await nav.push<bool>(MaterialPageRoute(
      builder: (_) => AppointmentFormPage(
        patient: Patient(id: a.patientId, fullName: a.patientName),
        initialProcedureId: a.procedureId,
        initialProcedureName: a.procedureName,
        initialStart: DateTime.now().add(const Duration(days: 1)),
      ),
    ));
    if (ok == true && mounted) nav.pop(true);
  }

  Future<void> _registerSession() async {
    final nav = Navigator.of(context);
    final created = await nav.push<Session>(MaterialPageRoute(
      builder: (_) => SessionFormPage(
        patient: Patient(id: a.patientId, fullName: a.patientName),
        appointment: a,
      ),
    ));
    if (created != null && mounted) nav.pop(true);
  }

  Future<void> _openSession() async {
    final nav = Navigator.of(context);
    final rows = await const SessionsRepository().byPatient(a.patientId);
    final s = rows.where((x) => x.appointmentId == a.id).firstOrNull;
    if (s == null || !mounted) return;
    await nav.push(MaterialPageRoute(builder: (_) => SessionDetailPage(sessionId: s.id!)));
    if (mounted) nav.pop(true);
  }

  Future<void> _openRecord() async {
    final nav = Navigator.of(context);
    nav.pop(false);
    await openPatientRecord(nav.context, a.patientId, initialTab: RecordTabs.appointments);
  }

  @override
  Widget build(BuildContext context) {
    final s = a.status;
    final actions = <Widget>[
      if (s == AppointmentStatus.agendado)
        FilledButton.icon(
            onPressed: () => _status(AppointmentStatus.confirmado),
            icon: const Icon(Icons.check_circle_outline, size: 18),
            label: const Text('Confirmar')),
      if (s == AppointmentStatus.agendado || s == AppointmentStatus.confirmado)
        OutlinedButton.icon(
            onPressed: () => _status(AppointmentStatus.emAtendimento),
            icon: const Icon(Icons.play_arrow_outlined, size: 18),
            label: const Text('Iniciar atendimento')),
      if (s.isOpen && !a.hasSession)
        FilledButton.icon(
            onPressed: _registerSession,
            icon: const Icon(Icons.medical_services_outlined, size: 18),
            label: const Text('Registrar atendimento')),
      if (s == AppointmentStatus.concluido && !a.hasSession)
        FilledButton.icon(
            onPressed: _registerSession,
            icon: const Icon(Icons.medical_services_outlined, size: 18),
            label: const Text('Registrar atendimento')),
      if (a.hasSession)
        OutlinedButton.icon(
            onPressed: _openSession, icon: const Icon(Icons.receipt_long_outlined, size: 18), label: const Text('Ver atendimento')),
      if (s == AppointmentStatus.agendado || s == AppointmentStatus.confirmado)
        OutlinedButton.icon(onPressed: _reschedule, icon: const Icon(Icons.event_repeat, size: 18), label: const Text('Reagendar')),
      if (s == AppointmentStatus.cancelado || s == AppointmentStatus.naoCompareceu)
        OutlinedButton.icon(onPressed: _bookAgain, icon: const Icon(Icons.event_repeat, size: 18), label: const Text('Agendar novamente')),
      if (s.isOpen && !a.hasSession) ...[
        OutlinedButton.icon(
            onPressed: () => _status(AppointmentStatus.naoCompareceu,
                confirm: 'Registrar que ${a.patientName} não compareceu? O horário fica livre na agenda.'),
            icon: const Icon(Icons.person_off_outlined, size: 18),
            label: const Text('Não compareceu')),
        OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => _status(AppointmentStatus.cancelado,
                confirm: 'Cancelar este agendamento? O horário fica livre e o registro continua no histórico.'),
            icon: const Icon(Icons.event_busy_outlined, size: 18),
            label: const Text('Cancelar')),
      ],
      TextButton.icon(onPressed: _openRecord, icon: const Icon(Icons.folder_shared_outlined, size: 18), label: const Text('Abrir prontuário')),
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(a.patientName, style: heading(22))),
            AppointmentStatusChip(s),
          ]),
          const SizedBox(height: 6),
          Text(a.procedureName, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text('${fmtDayLong(a.startsAt)} · ${fmtTime(a.startsAt)}–${fmtTime(a.endsAt)} (${fmtDuration(a.durationMin)})',
              style: const TextStyle(color: AppColors.muted)),
          if ((a.notes ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(a.notes!),
          ],
          const SizedBox(height: 18),
          if (_busy) const LinearProgressIndicator() else Wrap(spacing: 8, runSpacing: 8, children: actions),
        ]),
      ),
    );
  }
}
