import 'package:flutter/material.dart';

import '../../core/calculator.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';
import '../patients/patient_picker.dart';
import '../sessions/session_form_page.dart';

/// Calculadora comum + soma de procedimentos com desconto, parcelas e saldo.
/// Pode ser usada sem salvar nada; "Salvar no atendimento" leva o total
/// para um novo atendimento da paciente escolhida.
class CalculatorPage extends StatefulWidget {
  const CalculatorPage({super.key});

  @override
  State<CalculatorPage> createState() => _CalculatorPageState();
}

class _Line {
  _Line({String desc = '', int cents = 0})
      : desc = TextEditingController(text: desc),
        value = TextEditingController(text: cents > 0 ? formatMoneyPlain(cents) : '');
  final TextEditingController desc;
  final TextEditingController value;
  int get cents => parseMoney(value.text) ?? 0;
  void dispose() {
    desc.dispose();
    value.dispose();
  }
}

class _CalculatorPageState extends State<CalculatorPage> {
  // calculadora comum
  String _expr = '';
  String? _calcError;

  // soma de procedimentos
  final List<_Line> _lines = [_Line()];
  bool _discountPercent = true;
  final _discount = TextEditingController();
  final _paid = TextEditingController();
  int _installments = 1;

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    _discount.dispose();
    _paid.dispose();
    super.dispose();
  }

  // ---------- calculadora ----------
  double? get _result {
    if (_expr.isEmpty) return null;
    try {
      final trimmed = _expr.replaceFirst(RegExp(r'[+\-×÷]$'), '');
      return evaluateExpression(trimmed);
    } catch (_) {
      return null;
    }
  }

  void _key(String k) {
    setState(() {
      _calcError = null;
      switch (k) {
        case 'C':
          _expr = '';
        case '⌫':
          if (_expr.isNotEmpty) _expr = _expr.substring(0, _expr.length - 1);
        case '=':
          try {
            final v = evaluateExpression(_expr.replaceFirst(RegExp(r'[+\-×÷]$'), ''));
            _expr = formatCalcNumber(double.parse(v.toStringAsFixed(8)));
          } on CalcException catch (e) {
            _calcError = e.message;
          }
        case '+' || '−' || '×' || '÷':
          final op = k == '−' ? '-' : k;
          if (_expr.isEmpty) {
            if (op == '-') _expr = '-';
          } else if (RegExp(r'[+\-×÷]$').hasMatch(_expr)) {
            _expr = _expr.substring(0, _expr.length - 1) + op;
          } else {
            _expr += op;
          }
        case ',':
          final lastNum = RegExp(r'[0-9,]*$').stringMatch(_expr) ?? '';
          if (!lastNum.contains(',')) _expr += lastNum.isEmpty ? '0,' : ',';
        case '%':
          if (RegExp(r'[0-9]$').hasMatch(_expr)) _expr += '%';
        default:
          if (!_expr.endsWith('%')) _expr += k;
      }
    });
  }

  void _useInSum() {
    final r = _result;
    if (r == null || r <= 0) return;
    setState(() {
      final empty = _lines.where((l) => l.cents == 0 && l.desc.text.isEmpty).firstOrNull;
      final cents = (r * 100).round();
      if (empty != null) {
        empty.value.text = formatMoneyPlain(cents);
      } else {
        _lines.add(_Line(cents: cents));
      }
    });
  }

  // ---------- soma ----------
  int get _subtotal => _lines.fold(0, (a, l) => a + l.cents);
  int get _total {
    final raw = _discount.text.replaceAll(',', '.');
    return _discountPercent
        ? applyDiscount(_subtotal, percent: double.tryParse(raw) ?? 0)
        : applyDiscount(_subtotal, cents: parseMoney(_discount.text) ?? 0);
  }

  int get _remaining {
    final r = _total - (parseMoney(_paid.text) ?? 0);
    return r < 0 ? 0 : r;
  }

  Future<void> _fromCatalog() async {
    final list = await const ProceduresRepository().list();
    if (!mounted) return;
    if (list.isEmpty) {
      showSnack(context, 'Nenhum procedimento no catálogo. Cadastre em Financeiro → Procedimentos e preços.');
      return;
    }
    final p = await showDialog<Procedure>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Adicionar procedimento'),
        children: [
          for (final p in list)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, p),
              child: Row(children: [
                Expanded(child: Text(p.name)),
                Text(formatMoney(p.defaultPriceCents), style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
            ),
        ],
      ),
    );
    if (p == null) return;
    setState(() {
      final empty = _lines.where((l) => l.cents == 0 && l.desc.text.isEmpty).firstOrNull;
      if (empty != null) {
        empty.desc.text = p.name;
        empty.value.text = formatMoneyPlain(p.defaultPriceCents);
      } else {
        _lines.add(_Line(desc: p.name, cents: p.defaultPriceCents));
      }
    });
  }

  void _clear() {
    setState(() {
      for (final l in _lines) {
        l.dispose();
      }
      _lines
        ..clear()
        ..add(_Line());
      _discount.clear();
      _paid.clear();
      _installments = 1;
    });
  }

  Future<void> _saveToSession() async {
    if (_total <= 0) {
      showSnack(context, 'Some algum valor antes de salvar.', error: true);
      return;
    }
    final patient = await pickPatient(context);
    if (patient == null || !mounted) return;
    final items = [
      for (final l in _lines)
        if (l.cents > 0) {'descricao': l.desc.text.trim(), 'valor_centavos': l.cents},
      if (_subtotal != _total) {'descricao': 'Desconto', 'valor_centavos': _total - _subtotal},
    ];
    final names = _lines.map((l) => l.desc.text.trim()).where((t) => t.isNotEmpty).toList();
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SessionFormPage(
        patient: patient,
        presetCents: _total,
        calcItems: items,
        presetProcedureName: names.length == 1 ? names.first : (names.isEmpty ? '' : names.join(' + ')),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 60), children: [
      ContentWidth(
        maxWidth: 1240,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Calculadora', style: heading(28)),
          const SizedBox(height: 4),
          const Text('Use livremente; nada é salvo até você tocar em "Salvar no atendimento".',
              style: TextStyle(color: AppColors.muted)),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            final keypad = _keypadCard();
            final sum = _sumCard();
            if (c.maxWidth < 860) return Column(children: [sum, const SizedBox(height: 16), keypad]);
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 5, child: sum),
              const SizedBox(width: 16),
              Expanded(flex: 4, child: keypad),
            ]);
          }),
        ]),
      ),
    ]);
  }

  Widget _keypadCard() {
    const keys = [
      ['C', '⌫', '%', '÷'],
      ['7', '8', '9', '×'],
      ['4', '5', '6', '−'],
      ['1', '2', '3', '+'],
      ['0', ',', '='],
    ];
    final r = _result;
    return SectionCard(
      title: 'Calculadora',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_expr.isEmpty ? '0' : _expr.replaceAll('-', '−'),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500), textAlign: TextAlign.right),
            const SizedBox(height: 4),
            Text(_calcError ?? (r == null ? ' ' : '= ${formatCalcNumber(double.parse(r.toStringAsFixed(8)))}'),
                style: TextStyle(color: _calcError != null ? AppColors.danger : AppColors.muted, fontSize: 15)),
          ]),
        ),
        const SizedBox(height: 12),
        for (final row in keys)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              for (final k in row)
                Expanded(
                  flex: k == '0' ? 2 : 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: SizedBox(
                      height: 52,
                      child: k == '='
                          ? FilledButton(onPressed: () => _key(k), child: const Text('=', style: TextStyle(fontSize: 20)))
                          : OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: EdgeInsets.zero,
                                foregroundColor: RegExp(r'[0-9,]').hasMatch(k) ? AppColors.ink : AppColors.primary,
                              ),
                              onPressed: () => _key(k),
                              child: Text(k, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
                            ),
                    ),
                  ),
                ),
            ]),
          ),
        TextButton.icon(
          onPressed: (r ?? 0) > 0 ? _useInSum : null,
          icon: const Icon(Icons.playlist_add, size: 18),
          label: const Text('Usar resultado na soma'),
        ),
      ]),
    );
  }

  Widget _sumCard() {
    final parts = splitCents(_total, _installments);
    return SectionCard(
      title: 'Soma de procedimentos',
      trailing: TextButton(onPressed: _clear, child: const Text('Limpar')),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < _lines.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _lines[i].desc,
                  decoration: InputDecoration(labelText: 'Procedimento ${i + 1}', isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _lines[i].value,
                  keyboardType: TextInputType.number,
                  inputFormatters: [MoneyInputFormatter()],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Valor', prefixText: 'R\$ ', isDense: true),
                ),
              ),
              IconButton(
                tooltip: 'Remover',
                onPressed: _lines.length == 1
                    ? null
                    : () => setState(() {
                          _lines.removeAt(i).dispose();
                        }),
                icon: const Icon(Icons.close),
              ),
            ]),
          ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
              onPressed: () => setState(() => _lines.add(_Line())), icon: const Icon(Icons.add, size: 18), label: const Text('Adicionar valor')),
          OutlinedButton.icon(
              onPressed: _fromCatalog, icon: const Icon(Icons.spa_outlined, size: 18), label: const Text('Do catálogo')),
        ]),
        const Divider(height: 28),
        _row('Subtotal', formatMoney(_subtotal)),
        const SizedBox(height: 10),
        Row(children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [ButtonSegment(value: true, label: Text('%')), ButtonSegment(value: false, label: Text('R\$'))],
            selected: {_discountPercent},
            onSelectionChanged: (v) => setState(() {
              _discountPercent = v.first;
              _discount.clear();
            }),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: ValueKey(_discountPercent),
              controller: _discount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: _discountPercent ? null : [MoneyInputFormatter()],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: 'Desconto', isDense: true, suffixText: _discountPercent ? '%' : null),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        _row('Total', formatMoney(_total), strong: true),
        const SizedBox(height: 14),
        Row(children: [
          const Expanded(child: Text('Dividir em')),
          IconButton.outlined(
              onPressed: _installments > 1 ? () => setState(() => _installments--) : null, icon: const Icon(Icons.remove)),
          SizedBox(width: 44, child: Text('$_installments×', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
          IconButton.outlined(
              onPressed: _installments < 24 ? () => setState(() => _installments++) : null, icon: const Icon(Icons.add)),
        ]),
        if (_installments > 1 && _total > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              parts.toSet().length == 1
                  ? '$_installments parcelas de ${formatMoney(parts.first)}'
                  : '1ª de ${formatMoney(parts.first)} + ${_installments - 1}× de ${formatMoney(parts.last)}',
              style: const TextStyle(color: AppColors.muted),
            ),
          ),
        const SizedBox(height: 14),
        TextField(
          controller: _paid,
          keyboardType: TextInputType.number,
          inputFormatters: [MoneyInputFormatter()],
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Já pago', prefixText: 'R\$ ', isDense: true),
        ),
        const SizedBox(height: 10),
        _row('Saldo restante', formatMoney(_remaining), strong: true, color: _remaining > 0 ? AppColors.warning : AppColors.success),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _saveToSession,
          icon: const Icon(Icons.save_outlined),
          label: const Text('Salvar no atendimento'),
        ),
      ]),
    );
  }

  Widget _row(String label, String value, {bool strong = false, Color? color}) => Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontWeight: strong ? FontWeight.w600 : FontWeight.w400))),
        Text(value, style: strong ? heading(22, color: color ?? AppColors.ink) : const TextStyle(fontWeight: FontWeight.w600)),
      ]);
}
