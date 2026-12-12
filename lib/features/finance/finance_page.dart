import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/formatters.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';
import '../sessions/payment_dialog.dart';
import '../sessions/session_detail_page.dart';
import 'procedures_page.dart';

enum FinancePeriod { day, week, month }

class FinancePage extends StatefulWidget {
  const FinancePage({super.key});

  @override
  State<FinancePage> createState() => FinancePageState();
}

class _FinanceData {
  const _FinanceData(this.summary, this.payments, this.pending, this.expenses);
  final FinanceSummary summary;
  final List<Payment> payments;
  final List<SessionBalance> pending;
  final List<Expense> expenses;
}

class FinancePageState extends State<FinancePage> {
  FinancePeriod _period = FinancePeriod.month;
  DateTime _anchor = dayOf(DateTime.now());
  late Future<_FinanceData> _future = _load();
  int _section = 0;

  (DateTime, DateTime) get _range => switch (_period) {
        FinancePeriod.day => (_anchor, _anchor),
        FinancePeriod.week => (startOfWeek(_anchor), addDays(startOfWeek(_anchor), 6)),
        FinancePeriod.month => (startOfMonth(_anchor), endOfMonth(_anchor)),
      };

  String get _label {
    final (f, t) = _range;
    return switch (_period) {
      FinancePeriod.day => fmtDayLong(f),
      FinancePeriod.week => '${fmtDayShort(f)} – ${fmtDayShort(t)}',
      FinancePeriod.month => fmtMonthYear(f),
    };
  }

  Future<_FinanceData> _load() async {
    final (f, t) = _range;
    const repo = FinanceRepository();
    final r = await Future.wait([repo.summary(f, t), repo.payments(f, t), repo.pending(), repo.expenses(f, t)]);
    return _FinanceData(r[0] as FinanceSummary, r[1] as List<Payment>, r[2] as List<SessionBalance>, r[3] as List<Expense>);
  }

  void reload() => setState(() => _future = _load());

  void _shift(int dir) {
    _anchor = switch (_period) {
      FinancePeriod.day => addDays(_anchor, dir),
      FinancePeriod.week => addDays(_anchor, 7 * dir),
      FinancePeriod.month => DateTime(_anchor.year, _anchor.month + dir, 1),
    };
    reload();
  }

  Future<void> _addExpense() async {
    final e = await showDialog<Expense>(context: context, builder: (_) => const _ExpenseDialog());
    if (e == null) return;
    try {
      await const FinanceRepository().addExpense(e);
      reload();
      if (mounted) showSnack(context, 'Despesa registrada.');
    } catch (err) {
      if (mounted) showSnack(context, friendlyError(err), error: true);
    }
  }

  Future<void> _voidExpense(Expense e) async {
    final reason = await askVoidReason(context, title: 'Estornar despesa');
    if (reason == null) return;
    try {
      await const FinanceRepository().voidExpense(e.id!, reason);
      reload();
    } catch (err) {
      if (mounted) showSnack(context, friendlyError(err), error: true);
    }
  }

  Future<void> _openSession(String id) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionDetailPage(sessionId: id)));
    reload();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        reload();
        await _future;
      },
      child: ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 60), children: [
        ContentWidth(
          maxWidth: 1240,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Financeiro', style: heading(28)),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProceduresPage()));
                      reload();
                    },
                    icon: const Icon(Icons.spa_outlined, size: 18),
                    label: const Text('Procedimentos e preços'),
                  ),
                  FilledButton.icon(onPressed: _addExpense, icon: const Icon(Icons.add, size: 18), label: const Text('Nova despesa')),
                ]),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SegmentedButton<FinancePeriod>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: FinancePeriod.day, label: Text('Dia')),
                  ButtonSegment(value: FinancePeriod.week, label: Text('Semana')),
                  ButtonSegment(value: FinancePeriod.month, label: Text('Mês')),
                ],
                selected: {_period},
                onSelectionChanged: (s) {
                  _period = s.first;
                  reload();
                },
              ),
              IconButton.outlined(tooltip: 'Anterior', onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left)),
              IconButton.outlined(tooltip: 'Próximo', onPressed: () => _shift(1), icon: const Icon(Icons.chevron_right)),
              TextButton(
                  onPressed: () {
                    _anchor = dayOf(DateTime.now());
                    reload();
                  },
                  child: const Text('Hoje')),
              Text(_label, style: heading(18)),
            ]),
            const SizedBox(height: 16),
            FutureBuilder<_FinanceData>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
                }
                if (snap.hasError) return ErrorView(error: snap.error!, onRetry: reload);
                return _content(snap.data!);
              },
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _content(_FinanceData d) {
    final s = d.summary;
    final maxMethod = s.byMethod.values.fold<int>(0, (a, b) => a > b ? a : b);
    final maxProc = s.topProcedures.fold<int>(0, (a, b) => a > b.count ? a : b.count);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ResponsiveGrid(minItemWidth: 190, children: [
        StatTile(label: 'Recebido no período', value: formatMoney(s.receivedCents), icon: Icons.payments_outlined, color: AppColors.success),
        StatTile(label: 'Cobrado no período (${s.sessionsCount} atend.)', value: formatMoney(s.chargedCents), icon: Icons.request_quote_outlined),
        StatTile(label: 'Pendente do período', value: formatMoney(s.pendingPeriodCents), icon: Icons.hourglass_bottom, color: AppColors.warning),
        StatTile(label: 'Despesas', value: formatMoney(s.expensesCents), icon: Icons.shopping_bag_outlined, color: AppColors.danger),
        StatTile(
            label: 'Lucro estimado (recebido − despesas)',
            value: formatMoney(s.profitCents),
            icon: Icons.trending_up,
            color: s.profitCents >= 0 ? AppColors.success : AppColors.danger),
        StatTile(label: 'Total pendente (todas as datas)', value: formatMoney(s.pendingTotalCents), icon: Icons.account_balance_wallet_outlined, color: AppColors.warning),
      ]),
      const SizedBox(height: 16),
      LayoutBuilder(builder: (context, c) {
        final methods = SectionCard(
          title: 'Recebido por forma de pagamento',
          child: s.byMethod.isEmpty
              ? const Text('Nenhum recebimento no período.', style: TextStyle(color: AppColors.muted))
              : Column(children: [
                  for (final m in PaymentMethod.values)
                    if ((s.byMethod[m] ?? 0) > 0) _bar(m.label, formatMoney(s.byMethod[m]!), s.byMethod[m]! / maxMethod),
                ]),
        );
        final procs = SectionCard(
          title: 'Procedimentos mais realizados',
          child: s.topProcedures.isEmpty
              ? const Text('Nenhum atendimento no período.', style: TextStyle(color: AppColors.muted))
              : Column(children: [
                  for (final p in s.topProcedures)
                    _bar(p.name, '${p.count}× · ${formatMoney(p.totalCents)}', p.count / maxProc),
                ]),
        );
        if (c.maxWidth < 800) return Column(children: [methods, const SizedBox(height: 16), procs]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: methods),
          const SizedBox(width: 16),
          Expanded(child: procs),
        ]);
      }),
      const SizedBox(height: 16),
      SegmentedButton<int>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: 0, label: Text('Pagamentos (${d.payments.length})')),
          ButtonSegment(value: 1, label: Text('Pendentes (${d.pending.length})')),
          ButtonSegment(value: 2, label: Text('Despesas (${d.expenses.length})')),
        ],
        selected: {_section},
        onSelectionChanged: (v) => setState(() => _section = v.first),
      ),
      const SizedBox(height: 12),
      SectionCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: switch (_section) {
          0 => _paymentsList(d.payments),
          1 => _pendingList(d.pending),
          _ => _expensesList(d.expenses),
        },
      ),
    ]);
  }

  Widget _bar(String label, String value, double frac) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: frac.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: AppColors.primarySoft,
              color: AppColors.primary,
            ),
          ),
        ]),
      );

  Widget _paymentsList(List<Payment> list) {
    if (list.isEmpty) return const EmptyState(icon: Icons.payments_outlined, message: 'Nenhum pagamento no período.');
    return Column(children: [
      for (final p in list)
        ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: () => _openSession(p.sessionId),
          leading: Icon(p.voided ? Icons.block : Icons.check_circle_outline, color: p.voided ? AppColors.muted : AppColors.success),
          title: Text('${p.patientName ?? ''} · ${p.procedureName ?? ''}', overflow: TextOverflow.ellipsis),
          subtitle: Text('${formatDateTime(p.paidAt)} · ${p.method.label}${p.voided ? ' · estornado' : ''}'),
          trailing: Text(formatMoney(p.amountCents),
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  decoration: p.voided ? TextDecoration.lineThrough : null,
                  color: p.voided ? AppColors.muted : AppColors.ink)),
        ),
    ]);
  }

  Widget _pendingList(List<SessionBalance> list) {
    if (list.isEmpty) return const EmptyState(icon: Icons.task_alt, message: 'Nenhum valor pendente.');
    return Column(children: [
      for (final b in list)
        ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: () => _openSession(b.sessionId),
          leading: const Icon(Icons.hourglass_bottom, color: AppColors.warning),
          title: Text('${b.patientName} · ${b.procedureName}', overflow: TextOverflow.ellipsis),
          subtitle: Text('${formatDate(b.performedAt)} · cobrado ${formatMoney(b.chargedCents)} · recebido ${formatMoney(b.paidCents)}'),
          trailing: Text(formatMoney(b.pendingCents), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.warning)),
        ),
    ]);
  }

  Widget _expensesList(List<Expense> list) {
    if (list.isEmpty) return const EmptyState(icon: Icons.shopping_bag_outlined, message: 'Nenhuma despesa no período.');
    return Column(children: [
      for (final e in list)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(e.voided ? Icons.block : Icons.shopping_bag_outlined, color: e.voided ? AppColors.muted : AppColors.danger),
          title: Text(e.description,
              style: TextStyle(decoration: e.voided ? TextDecoration.lineThrough : null)),
          subtitle: Text([
            formatDate(e.spentOn),
            if ((e.category ?? '').isNotEmpty) e.category!,
            if (e.method != null) e.method!.label,
            if (e.voided) 'estornada: ${e.voidReason}',
          ].join(' · ')),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(formatMoney(e.amountCents), style: const TextStyle(fontWeight: FontWeight.w700)),
            if (!e.voided)
              PopupMenuButton<String>(
                onSelected: (_) => _voidExpense(e),
                itemBuilder: (_) => const [PopupMenuItem(value: 'void', child: Text('Estornar'))],
              ),
          ]),
        ),
    ]);
  }
}

class _ExpenseDialog extends StatefulWidget {
  const _ExpenseDialog();

  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  final _form = GlobalKey<FormState>();
  final _desc = TextEditingController();
  final _cat = TextEditingController();
  final _amount = TextEditingController();
  DateTime _date = DateTime.now();
  PaymentMethod? _method;

  @override
  void dispose() {
    _desc.dispose();
    _cat.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const cats = ['Produtos', 'Aluguel', 'Equipamentos', 'Marketing', 'Contas', 'Impostos', 'Outros'];
    return AlertDialog(
      title: const Text('Nova despesa'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextFormField(
                controller: _desc,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Descrição *'),
                validator: (v) => (v == null || v.trim().length < 2) ? 'Informe a descrição' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amount,
                keyboardType: TextInputType.number,
                inputFormatters: [MoneyInputFormatter()],
                decoration: const InputDecoration(labelText: 'Valor *', prefixText: 'R\$ '),
                validator: (v) => (parseMoney(v) ?? 0) <= 0 ? 'Informe o valor' : null,
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: () async {
                  final d = await showDatePicker(
                      context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 365)));
                  if (d != null) setState(() => _date = d);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Data', suffixIcon: Icon(Icons.calendar_today_outlined, size: 20)),
                  child: Text(formatDate(_date)),
                ),
              ),
              const SizedBox(height: 12),
              const Text('Categoria'),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final c in cats)
                  ChoiceChip(label: Text(c), selected: _cat.text == c, onSelected: (_) => setState(() => _cat.text = c)),
              ]),
              const SizedBox(height: 12),
              const Text('Forma de pagamento'),
              const SizedBox(height: 6),
              PaymentMethodPicker(value: _method, onChanged: (m) => setState(() => _method = m)),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(
                context,
                Expense(
                  description: _desc.text,
                  category: _cat.text,
                  amountCents: parseMoney(_amount.text)!,
                  spentOn: _date,
                  method: _method,
                ));
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
