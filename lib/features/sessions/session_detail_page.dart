import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import '../patients/navigation.dart';
import 'payment_dialog.dart';
import 'session_form_page.dart';

class SessionDetailPage extends StatefulWidget {
  const SessionDetailPage({super.key, required this.sessionId});
  final String sessionId;

  @override
  State<SessionDetailPage> createState() => _SessionDetailPageState();
}

class _Data {
  const _Data(this.session, this.balance, this.payments, this.patient, this.history);
  final Session session;
  final SessionBalance balance;
  final List<Payment> payments;
  final Patient patient;
  final List<AuditEntry> history;
}

const _fieldLabels = {
  'procedure_name': 'Procedimento',
  'performed_at': 'Data e horário',
  'region': 'Região tratada',
  'products': 'Produtos utilizados',
  'professional_notes': 'Observações da profissional',
  'evolution': 'Evolução do tratamento',
  'aftercare': 'Recomendações pós-procedimento',
  'amount_charged': 'Valor cobrado',
};

class _SessionDetailPageState extends State<SessionDetailPage> {
  late Future<_Data> _future = _load();

  Future<_Data> _load() async {
    const repo = SessionsRepository();
    final s = await repo.get(widget.sessionId);
    final r = await Future.wait([
      repo.balance(widget.sessionId),
      repo.payments(widget.sessionId),
      const PatientRepository().getById(s.patientId),
      repo.history(widget.sessionId),
    ]);
    return _Data(s, r[0] as SessionBalance, r[1] as List<Payment>, r[2] as Patient, r[3] as List<AuditEntry>);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _addPayment(_Data d) async {
    final input = await showPaymentDialog(context, pendingCents: d.balance.pendingCents);
    if (input == null) return;
    try {
      await const SessionsRepository().addPayment(
          sessionId: d.session.id!, patientId: d.session.patientId, amountCents: input.cents, method: input.method, notes: input.notes);
      _reload();
      if (mounted) showSnack(context, 'Pagamento registrado.');
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _void(Payment p) async {
    final reason = await askVoidReason(context);
    if (reason == null) return;
    try {
      await const SessionsRepository().voidPayment(p.id, reason);
      _reload();
      if (mounted) showSnack(context, 'Pagamento estornado.');
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _edit(_Data d) async {
    final updated = await Navigator.of(context).push<Session>(MaterialPageRoute(
      builder: (_) => SessionFormPage(patient: d.patient, editing: d.session),
    ));
    if (updated != null) _reload();
  }

  String _fmtField(String k, Object? v) {
    if (v == null || '$v'.trim().isEmpty) return '—';
    if (k == 'amount_charged') return formatMoney(centsFromDb(v));
    if (k == 'performed_at') return formatDateTime(DateTime.tryParse('$v'));
    return '$v';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Atendimento'),
      ),
      body: FutureBuilder<_Data>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
          final d = snap.data!;
          final s = d.session, b = d.balance;
          final rows = <(String, String?)>[
            ('Data e horário', formatDateTime(s.performedAt)),
            ('Região tratada', s.region),
            ('Produtos utilizados', s.products),
            ('Observações da profissional', s.professionalNotes),
            ('Evolução do tratamento', s.evolution),
            ('Recomendações pós-procedimento', s.aftercare),
            ('Registrado por', s.createdByName),
          ];
          return ListView(padding: const EdgeInsets.all(20), children: [
            ContentWidth(
              maxWidth: 860,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(s.procedureName, style: heading(26)),
                const SizedBox(height: 4),
                InkWell(
                  onTap: () => openPatientRecord(context, d.patient.id!, initialTab: RecordTabs.sessions),
                  child: Text(d.patient.fullName,
                      style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 16),
                ResponsiveGrid(minItemWidth: 180, children: [
                  StatTile(label: 'Valor cobrado', value: formatMoney(b.chargedCents), icon: Icons.request_quote_outlined),
                  StatTile(label: 'Valor recebido', value: formatMoney(b.paidCents), icon: Icons.payments_outlined, color: AppColors.success),
                  StatTile(
                      label: 'Saldo pendente',
                      value: formatMoney(b.pendingCents),
                      icon: Icons.hourglass_bottom,
                      color: b.pendingCents > 0 ? AppColors.warning : AppColors.success),
                ]),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Pagamentos',
                  trailing: b.pendingCents > 0
                      ? FilledButton.icon(
                          onPressed: () => _addPayment(d),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Registrar pagamento'))
                      : const Text('Quitado', style: TextStyle(color: AppColors.success, fontWeight: FontWeight.w700)),
                  child: d.payments.isEmpty
                      ? const Text('Nenhum pagamento registrado.', style: TextStyle(color: AppColors.muted))
                      : Column(children: [
                          for (final p in d.payments)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(p.voided ? Icons.block : Icons.check_circle_outline,
                                  color: p.voided ? AppColors.muted : AppColors.success),
                              title: Text('${formatMoney(p.amountCents)} · ${p.method.label}',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      decoration: p.voided ? TextDecoration.lineThrough : null,
                                      color: p.voided ? AppColors.muted : AppColors.ink)),
                              subtitle: Text([
                                formatDateTime(p.paidAt),
                                if (p.createdByName != null) p.createdByName!,
                                if ((p.notes ?? '').isNotEmpty) p.notes!,
                                if (p.voided) 'Estornado: ${p.voidReason}',
                              ].join(' · ')),
                              trailing: p.voided
                                  ? null
                                  : TextButton(onPressed: () => _void(p), child: const Text('Estornar')),
                            ),
                        ]),
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Detalhes',
                  trailing: TextButton.icon(
                      onPressed: () => _edit(d), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Editar')),
                  child: Column(children: [
                    for (final r in rows)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SizedBox(width: 190, child: Text(r.$1, style: const TextStyle(color: AppColors.muted, fontSize: 13))),
                          Expanded(child: SelectableText((r.$2 ?? '').trim().isEmpty ? '—' : r.$2!)),
                        ]),
                      ),
                    if (s.calcItems != null && s.calcItems!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const SizedBox(
                              width: 190, child: Text('Cálculo', style: TextStyle(color: AppColors.muted, fontSize: 13))),
                          Expanded(
                            child: Text(s.calcItems!
                                .map((e) => '${(e['descricao'] ?? '').toString().isEmpty ? 'Item' : e['descricao']}: '
                                    '${formatMoney(((e['valor_centavos'] ?? 0) as num).toInt())}')
                                .join('\n')),
                          ),
                        ]),
                      ),
                  ]),
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Histórico de alterações',
                  child: d.history.isEmpty
                      ? const Text('Sem alterações desde o registro.', style: TextStyle(color: AppColors.muted))
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          for (final h in d.history) ...[
                            Text('${formatDateTime(h.changedAt)} · por ${h.changedByName}',
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            for (final k in _fieldLabels.keys)
                              if ('${h.oldData[k]}' != '${h.newData[k]}')
                                Padding(
                                  padding: const EdgeInsets.only(top: 4, left: 8),
                                  child: Text('${_fieldLabels[k]}: ${_fmtField(k, h.oldData[k])} → ${_fmtField(k, h.newData[k])}'),
                                ),
                            const SizedBox(height: 12),
                          ],
                        ]),
                ),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}
