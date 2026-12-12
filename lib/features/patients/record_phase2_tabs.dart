import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/formatters.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';
import '../../data/models.dart';
import '../agenda/agenda_page.dart';
import '../agenda/appointment_form_page.dart';
import '../agenda/appointment_sheet.dart';
import '../sessions/payment_dialog.dart';
import '../sessions/session_detail_page.dart';
import '../sessions/session_form_page.dart';

/// Base: aba que recarrega quando algo muda no prontuário.
abstract class _ReloadingTabState<T extends StatefulWidget, D> extends State<T> {
  late Future<D> future = fetch();
  ValueNotifier<int> get changes;
  Future<D> fetch();

  void reload() {
    if (mounted) setState(() => future = fetch());
  }

  @override
  void initState() {
    super.initState();
    changes.addListener(reload);
  }

  @override
  void dispose() {
    changes.removeListener(reload);
    super.dispose();
  }

  Widget buildData(BuildContext context, D data);

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        reload();
        await future;
      },
      child: FutureBuilder<D>(
        future: future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: reload);
          return buildData(context, snap.data as D);
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------
// ATENDIMENTOS
// ---------------------------------------------------------------------
class SessionsTab extends StatefulWidget {
  const SessionsTab({super.key, required this.patient, required this.changes, required this.onChanged});
  final Patient patient;
  final ValueNotifier<int> changes;
  final VoidCallback onChanged;

  @override
  State<SessionsTab> createState() => _SessionsTabState();
}

class _SessionsTabState extends _ReloadingTabState<SessionsTab, (List<Session>, Map<String, SessionBalance>)> {
  @override
  ValueNotifier<int> get changes => widget.changes;

  @override
  Future<(List<Session>, Map<String, SessionBalance>)> fetch() async {
    const repo = SessionsRepository();
    final r = await Future.wait([repo.byPatient(widget.patient.id!), repo.balancesByPatient(widget.patient.id!)]);
    final balances = {for (final b in r[1] as List<SessionBalance>) b.sessionId: b};
    return (r[0] as List<Session>, balances);
  }

  Future<void> _new() async {
    final s = await Navigator.of(context).push<Session>(
      MaterialPageRoute(builder: (_) => SessionFormPage(patient: widget.patient)),
    );
    if (s != null) widget.onChanged();
  }

  Future<void> _open(Session s) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionDetailPage(sessionId: s.id!)));
    widget.onChanged();
  }

  @override
  Widget buildData(BuildContext context, (List<Session>, Map<String, SessionBalance>) data) {
    final (list, balances) = data;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Row(children: [
        Expanded(child: Text('Histórico de atendimentos', style: heading(19))),
        FilledButton.icon(onPressed: _new, icon: const Icon(Icons.add, size: 18), label: const Text('Registrar atendimento')),
      ]),
      const SizedBox(height: 12),
      if (list.isEmpty)
        const SectionCard(child: EmptyState(icon: Icons.medical_services_outlined, message: 'Nenhum atendimento registrado.'))
      else
        for (final s in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: AppColors.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _open(s),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(s.procedureName, style: const TextStyle(fontWeight: FontWeight.w700))),
                      _BalanceChip(balances[s.id]),
                    ]),
                    const SizedBox(height: 4),
                    Text([
                      formatDateTime(s.performedAt),
                      if ((s.region ?? '').isNotEmpty) s.region!,
                    ].join(' · '), style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    if ((s.evolution ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Evolução: ${s.evolution}', maxLines: 2, overflow: TextOverflow.ellipsis),
                    ],
                  ]),
                ),
              ),
            ),
          ),
    ]);
  }
}

class _BalanceChip extends StatelessWidget {
  const _BalanceChip(this.b);
  final SessionBalance? b;

  @override
  Widget build(BuildContext context) {
    if (b == null) return const SizedBox.shrink();
    final paid = b!.pendingCents == 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(formatMoney(b!.chargedCents), style: const TextStyle(fontWeight: FontWeight.w700)),
      Text(paid ? 'Pago' : 'Pendente ${formatMoney(b!.pendingCents)}',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: paid ? AppColors.success : AppColors.warning)),
    ]);
  }
}

// ---------------------------------------------------------------------
// PROCEDIMENTOS REALIZADOS (resumo por procedimento)
// ---------------------------------------------------------------------
class ProceduresDoneTab extends StatefulWidget {
  const ProceduresDoneTab({super.key, required this.patientId, required this.changes});
  final String patientId;
  final ValueNotifier<int> changes;

  @override
  State<ProceduresDoneTab> createState() => _ProceduresDoneTabState();
}

class _ProceduresDoneTabState extends _ReloadingTabState<ProceduresDoneTab, List<Session>> {
  @override
  ValueNotifier<int> get changes => widget.changes;

  @override
  Future<List<Session>> fetch() => const SessionsRepository().byPatient(widget.patientId);

  @override
  Widget buildData(BuildContext context, List<Session> list) {
    final groups = <String, List<Session>>{};
    for (final s in list) {
      groups.putIfAbsent(s.procedureName, () => []).add(s);
    }
    final entries = groups.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Procedimentos realizados', style: heading(19)),
      const SizedBox(height: 12),
      if (entries.isEmpty)
        const SectionCard(child: EmptyState(icon: Icons.spa_outlined, message: 'Nenhum procedimento realizado ainda.'))
      else
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SectionCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700))),
                  Text('${e.value.length} ${e.value.length == 1 ? 'sessão' : 'sessões'}',
                      style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 4),
                Text(
                  'Primeira: ${formatDate(e.value.last.performedAt)} · Última: ${formatDate(e.value.first.performedAt)} · '
                  'Total cobrado: ${formatMoney(e.value.fold(0, (a, s) => a + s.chargedCents))}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final s in e.value.reversed)
                    ActionChip(
                      label: Text(formatDate(s.performedAt)),
                      onPressed: () => Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => SessionDetailPage(sessionId: s.id!)))
                          .then((_) => reload()),
                    ),
                ]),
              ]),
            ),
          ),
    ]);
  }
}

// ---------------------------------------------------------------------
// FINANCEIRO DA PACIENTE
// ---------------------------------------------------------------------
class PatientFinanceTab extends StatefulWidget {
  const PatientFinanceTab({super.key, required this.patientId, required this.changes, required this.onChanged});
  final String patientId;
  final ValueNotifier<int> changes;
  final VoidCallback onChanged;

  @override
  State<PatientFinanceTab> createState() => _PatientFinanceTabState();
}

class _PatientFinanceTabState extends _ReloadingTabState<PatientFinanceTab, (List<SessionBalance>, List<Payment>)> {
  @override
  ValueNotifier<int> get changes => widget.changes;

  @override
  Future<(List<SessionBalance>, List<Payment>)> fetch() async {
    const repo = SessionsRepository();
    final r = await Future.wait([repo.balancesByPatient(widget.patientId), repo.paymentsByPatient(widget.patientId)]);
    return (r[0] as List<SessionBalance>, r[1] as List<Payment>);
  }

  Future<void> _pay(SessionBalance b) async {
    final input = await showPaymentDialog(context, pendingCents: b.pendingCents);
    if (input == null) return;
    try {
      await const SessionsRepository().addPayment(
          sessionId: b.sessionId, patientId: b.patientId, amountCents: input.cents, method: input.method, notes: input.notes);
      if (mounted) showSnack(context, 'Pagamento registrado.');
      widget.onChanged();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget buildData(BuildContext context, (List<SessionBalance>, List<Payment>) data) {
    final (balances, payments) = data;
    final charged = balances.fold(0, (a, b) => a + b.chargedCents);
    final paid = balances.fold(0, (a, b) => a + b.paidCents);
    final pending = balances.fold(0, (a, b) => a + b.pendingCents);
    final open = balances.where((b) => b.pendingCents > 0).toList();
    return ListView(padding: const EdgeInsets.all(20), children: [
      ResponsiveGrid(minItemWidth: 170, children: [
        StatTile(label: 'Total cobrado', value: formatMoney(charged), icon: Icons.request_quote_outlined),
        StatTile(label: 'Total recebido', value: formatMoney(paid), icon: Icons.payments_outlined, color: AppColors.success),
        StatTile(label: 'Pendente', value: formatMoney(pending), icon: Icons.hourglass_bottom,
            color: pending > 0 ? AppColors.warning : AppColors.success),
      ]),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Valores pendentes',
        child: open.isEmpty
            ? const Text('Nada pendente.', style: TextStyle(color: AppColors.muted))
            : Column(children: [
                for (final b in open)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(b.procedureName),
                    subtitle: Text('${formatDate(b.performedAt)} · cobrado ${formatMoney(b.chargedCents)} · recebido ${formatMoney(b.paidCents)}'),
                    trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                      Text(formatMoney(b.pendingCents), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.warning)),
                      FilledButton(onPressed: () => _pay(b), child: const Text('Receber')),
                    ]),
                  ),
              ]),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Histórico de pagamentos',
        child: payments.isEmpty
            ? const Text('Nenhum pagamento registrado.', style: TextStyle(color: AppColors.muted))
            : Column(children: [
                for (final p in payments)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => SessionDetailPage(sessionId: p.sessionId)))
                        .then((_) => widget.onChanged()),
                    leading: Icon(p.voided ? Icons.block : Icons.check_circle_outline,
                        color: p.voided ? AppColors.muted : AppColors.success),
                    title: Text('${formatMoney(p.amountCents)} · ${p.method.label}',
                        style: TextStyle(decoration: p.voided ? TextDecoration.lineThrough : null)),
                    subtitle: Text('${formatDateTime(p.paidAt)} · ${p.procedureName ?? ''}${p.voided ? ' · estornado' : ''}'),
                  ),
              ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------
// AGENDAMENTOS DA PACIENTE
// ---------------------------------------------------------------------
class PatientAppointmentsTab extends StatefulWidget {
  const PatientAppointmentsTab({super.key, required this.patient, required this.changes, required this.onChanged});
  final Patient patient;
  final ValueNotifier<int> changes;
  final VoidCallback onChanged;

  @override
  State<PatientAppointmentsTab> createState() => _PatientAppointmentsTabState();
}

class _PatientAppointmentsTabState extends _ReloadingTabState<PatientAppointmentsTab, List<Appointment>> {
  @override
  ValueNotifier<int> get changes => widget.changes;

  @override
  Future<List<Appointment>> fetch() => const AppointmentsRepository().byPatient(widget.patient.id!);

  Future<void> _new() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => AppointmentFormPage(patient: widget.patient, initialStart: addDays(DateTime.now(), 1).add(const Duration(hours: 9))),
    ));
    if (ok == true) widget.onChanged();
  }

  Future<void> _open(Appointment a) async {
    if (await showAppointmentSheet(context, a)) widget.onChanged();
  }

  @override
  Widget buildData(BuildContext context, List<Appointment> list) {
    final now = DateTime.now();
    final upcoming = list.where((a) => a.endsAt.isAfter(now) && a.status.isOpen).toList().reversed.toList();
    final past = list.where((a) => !(a.endsAt.isAfter(now) && a.status.isOpen)).toList();
    return ListView(padding: const EdgeInsets.all(20), children: [
      Row(children: [
        Expanded(child: Text('Próximos', style: heading(19))),
        FilledButton.icon(onPressed: _new, icon: const Icon(Icons.add, size: 18), label: const Text('Agendar')),
      ]),
      const SizedBox(height: 10),
      if (upcoming.isEmpty)
        const Text('Nenhum agendamento futuro.', style: TextStyle(color: AppColors.muted))
      else
        for (final a in upcoming)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: AppointmentTile(a, showDate: true, onTap: () => _open(a))),
      const SizedBox(height: 20),
      Text('Anteriores', style: heading(19)),
      const SizedBox(height: 10),
      if (past.isEmpty)
        const Text('Nenhum agendamento anterior.', style: TextStyle(color: AppColors.muted))
      else
        for (final a in past)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: AppointmentTile(a, showDate: true, onTap: () => _open(a))),
    ]);
  }
}
