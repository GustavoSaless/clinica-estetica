import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/formatters.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';
import '../../data/models.dart';
import '../finance/procedure_field.dart';
import '../patients/patient_picker.dart';
import 'payment_dialog.dart';
import 'session_detail_page.dart';

/// Registrar atendimento (novo) ou editar ([editing]).
/// Ao criar, abre o detalhe do atendimento e devolve a sessão criada.
class SessionFormPage extends StatefulWidget {
  const SessionFormPage({
    super.key,
    this.patient,
    this.appointment,
    this.editing,
    this.presetCents,
    this.calcItems,
    this.presetProcedureName,
  });

  final Patient? patient;
  final Appointment? appointment;
  final Session? editing;
  final int? presetCents;
  final List<Map<String, dynamic>>? calcItems;
  final String? presetProcedureName;

  @override
  State<SessionFormPage> createState() => _SessionFormPageState();
}

class _SessionFormPageState extends State<SessionFormPage> {
  Patient? _patient;
  String? _procedureId;
  String _procedureName = '';
  late DateTime _when;
  final _region = TextEditingController();
  final _products = TextEditingController();
  final _notes = TextEditingController();
  final _evolution = TextEditingController();
  final _aftercare = TextEditingController();
  final _charged = TextEditingController();
  final _payNow = TextEditingController();
  PaymentMethod? _method;
  bool _saving = false;
  bool _submitted = false;
  String? _payError;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    final a = widget.appointment;
    _patient = widget.patient;
    if (e != null) {
      _procedureId = e.procedureId;
      _procedureName = e.procedureName;
      _when = e.performedAt;
      _region.text = e.region ?? '';
      _products.text = e.products ?? '';
      _notes.text = e.professionalNotes ?? '';
      _evolution.text = e.evolution ?? '';
      _aftercare.text = e.aftercare ?? '';
      _charged.text = formatMoneyPlain(e.chargedCents);
    } else {
      _procedureId = a?.procedureId;
      _procedureName = a?.procedureName ?? widget.presetProcedureName ?? '';
      _when = a != null && a.startsAt.isBefore(DateTime.now()) ? a.startsAt : DateTime.now();
      if (widget.presetCents != null) _charged.text = formatMoneyPlain(widget.presetCents!);
    }
  }

  @override
  void dispose() {
    for (final c in [_region, _products, _notes, _evolution, _aftercare, _charged, _payNow]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickWhen() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_when),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    final tt = t ?? TimeOfDay.fromDateTime(_when);
    setState(() => _when = DateTime(d.year, d.month, d.day, tt.hour, tt.minute));
  }

  Future<void> _save() async {
    setState(() {
      _submitted = true;
      _payError = null;
    });
    if (_patient == null || _procedureName.trim().length < 2) return;
    final charged = parseMoney(_charged.text) ?? 0;
    final pay = parseMoney(_payNow.text) ?? 0;
    if (!_isEdit && pay > 0) {
      if (pay > charged) return setState(() => _payError = 'O pagamento não pode ser maior que o valor cobrado');
      if (_method == null) return setState(() => _payError = 'Escolha a forma de pagamento');
    }
    setState(() => _saving = true);
    final data = Session(
      id: widget.editing?.id,
      patientId: _patient!.id!,
      appointmentId: widget.editing?.appointmentId ?? widget.appointment?.id,
      procedureId: _procedureId,
      procedureName: _procedureName,
      performedAt: _when,
      region: _region.text,
      products: _products.text,
      professionalNotes: _notes.text,
      evolution: _evolution.text,
      aftercare: _aftercare.text,
      chargedCents: charged,
      calcItems: widget.editing?.calcItems ?? widget.calcItems,
    );
    try {
      const repo = SessionsRepository();
      if (_isEdit) {
        final updated = await repo.update(widget.editing!.id!, data);
        if (!mounted) return;
        showSnack(context, 'Atendimento atualizado. A versão anterior fica no histórico.');
        Navigator.pop(context, updated);
      } else {
        final created = await repo.create(data, initialPaymentCents: pay, method: _method);
        if (!mounted) return;
        showSnack(context, 'Atendimento registrado.');
        final nav = Navigator.of(context);
        nav.pop(created);
        nav.push(MaterialPageRoute(builder: (_) => SessionDetailPage(sessionId: created.id!)));
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(TextEditingController c, String label, {int lines = 2}) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: TextField(
          controller: c,
          minLines: lines,
          maxLines: lines + 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final charged = parseMoney(_charged.text) ?? 0;
    final pay = parseMoney(_payNow.text) ?? 0;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        title: Text(_isEdit ? 'Editar atendimento' : 'Registrar atendimento'),
      ),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        ContentWidth(
          maxWidth: 760,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                PatientSelectorField(
                  patient: _patient,
                  locked: _isEdit || widget.appointment != null,
                  onChanged: (p) => setState(() => _patient = p),
                  error: _submitted && _patient == null ? 'Selecione a paciente' : null,
                ),
                if (widget.appointment != null) ...[
                  const SizedBox(height: 8),
                  Text('Vinculado ao agendamento de ${fmtDayShort(widget.appointment!.startsAt)} às '
                      '${fmtTime(widget.appointment!.startsAt)}. Ao salvar, o agendamento fica como concluído.',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ],
                const SizedBox(height: 16),
                InkWell(
                  onTap: _pickWhen,
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Data e horário', suffixIcon: Icon(Icons.event, size: 20)),
                    child: Text(formatDateTime(_when)),
                  ),
                ),
                const SizedBox(height: 14),
                ProcedureField(
                  initialName: _procedureName,
                  initialProcedureId: _procedureId,
                  errorText: _submitted && _procedureName.trim().length < 2 ? 'Informe o procedimento' : null,
                  onChanged: (p, name) => setState(() {
                    _procedureId = p?.id;
                    _procedureName = name;
                    if (p != null && !_isEdit && (parseMoney(_charged.text) ?? 0) == 0 && p.defaultPriceCents > 0) {
                      _charged.text = formatMoneyPlain(p.defaultPriceCents);
                    }
                  }),
                ),
                _field(_region, 'Região tratada', lines: 1),
                _field(_products, 'Produtos utilizados'),
                _field(_notes, 'Observações da profissional'),
                _field(_evolution, 'Evolução do tratamento'),
                _field(_aftercare, 'Recomendações pós-procedimento'),
              ]),
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Valores',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextField(
                  controller: _charged,
                  keyboardType: TextInputType.number,
                  inputFormatters: [MoneyInputFormatter()],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Valor cobrado', prefixText: 'R\$ '),
                ),
                if (widget.calcItems != null && widget.calcItems!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Vindo da calculadora: ${widget.calcItems!.map((e) => e['descricao'] ?? '').where((e) => '$e'.isNotEmpty).join(', ')}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ],
                if (!_isEdit) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _payNow,
                    keyboardType: TextInputType.number,
                    inputFormatters: [MoneyInputFormatter()],
                    onChanged: (_) => setState(() => _payError = null),
                    decoration: InputDecoration(
                      labelText: 'Valor pago agora (opcional)',
                      prefixText: 'R\$ ',
                      suffixIcon: charged > 0
                          ? TextButton(
                              onPressed: () => setState(() => _payNow.text = formatMoneyPlain(charged)),
                              child: const Text('Valor total'))
                          : null,
                    ),
                  ),
                  if (pay > 0) ...[
                    const SizedBox(height: 12),
                    const Text('Forma de pagamento'),
                    const SizedBox(height: 8),
                    PaymentMethodPicker(value: _method, onChanged: (m) => setState(() => _method = m)),
                  ],
                  const SizedBox(height: 14),
                  _summaryRow('Cobrado', charged),
                  _summaryRow('Recebido agora', pay),
                  _summaryRow('Saldo pendente', (charged - pay).clamp(0, charged), strong: true),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text('Pagamentos são registrados na tela do atendimento.',
                        style: TextStyle(color: AppColors.muted, fontSize: 13)),
                  ),
                if (_payError != null) ...[
                  const SizedBox(height: 10),
                  Text(_payError!, style: TextStyle(color: Colors.red.shade700)),
                ],
              ]),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check),
              label: Text(_isEdit ? 'Salvar alterações' : 'Registrar atendimento'),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _summaryRow(String label, int cents, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: strong ? AppColors.ink : AppColors.muted))),
          Text(formatMoney(cents),
              style: TextStyle(fontWeight: strong ? FontWeight.w700 : FontWeight.w500, color: strong ? AppColors.warning : AppColors.ink)),
        ]),
      );
}
