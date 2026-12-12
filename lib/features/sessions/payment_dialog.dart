import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../data/agenda_finance_models.dart';

typedef PaymentInput = ({int cents, PaymentMethod method, String notes});

/// Pede valor (até o saldo pendente) e forma de pagamento.
Future<PaymentInput?> showPaymentDialog(BuildContext context, {required int pendingCents}) =>
    showDialog<PaymentInput>(context: context, builder: (_) => _PaymentDialog(pendingCents));

class PaymentMethodPicker extends StatelessWidget {
  const PaymentMethodPicker({super.key, required this.value, required this.onChanged});
  final PaymentMethod? value;
  final ValueChanged<PaymentMethod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final m in PaymentMethod.values)
        ChoiceChip(label: Text(m.label), selected: value == m, onSelected: (_) => onChanged(m)),
    ]);
  }
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog(this.pending);
  final int pending;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  late final _amount = TextEditingController(text: formatMoneyPlain(widget.pending));
  final _notes = TextEditingController();
  PaymentMethod? _method;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _submit() {
    final cents = parseMoney(_amount.text) ?? 0;
    if (cents <= 0) return setState(() => _error = 'Informe o valor');
    if (cents > widget.pending) return setState(() => _error = 'Maior que o saldo pendente (${formatMoney(widget.pending)})');
    if (_method == null) return setState(() => _error = 'Escolha a forma de pagamento');
    Navigator.pop(context, (cents: cents, method: _method!, notes: _notes.text));
  }

  @override
  Widget build(BuildContext context) {
    final cents = parseMoney(_amount.text) ?? 0;
    final rest = widget.pending - cents;
    return AlertDialog(
      title: const Text('Registrar pagamento'),
      content: SizedBox(
        width: 440,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Saldo pendente: ${formatMoney(widget.pending)}'),
          const SizedBox(height: 14),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [MoneyInputFormatter()],
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(labelText: 'Valor recebido', prefixText: 'R\$ '),
          ),
          const SizedBox(height: 6),
          if (cents > 0 && rest >= 0)
            Text(rest == 0 ? 'Quita o atendimento.' : 'Pagamento parcial. Fica pendente: ${formatMoney(rest)}',
                style: const TextStyle(fontSize: 13, color: Color(0xFF8A7F82))),
          const SizedBox(height: 14),
          const Text('Forma de pagamento'),
          const SizedBox(height: 8),
          PaymentMethodPicker(value: _method, onChanged: (m) => setState(() {
                _method = m;
                _error = null;
              })),
          const SizedBox(height: 14),
          TextField(controller: _notes, decoration: const InputDecoration(labelText: 'Observação (opcional)')),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: Colors.red.shade700)),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _submit, child: const Text('Registrar')),
      ],
    );
  }
}

/// Pede o motivo de um estorno.
Future<String?> askVoidReason(BuildContext context, {String title = 'Estornar pagamento'}) async {
  final ctrl = TextEditingController();
  final r = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('O lançamento não é apagado: fica marcado como estornado e deixa de contar como recebido.'),
          const SizedBox(height: 12),
          TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'Motivo *')),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            if (ctrl.text.trim().isNotEmpty) Navigator.pop(c, ctrl.text.trim());
          },
          child: const Text('Estornar'),
        ),
      ],
    ),
  );
  ctrl.dispose();
  return r;
}
