import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// Dinheiro sempre em centavos (int) dentro do app.
final _brl = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$', decimalDigits: 2);
final _plain = NumberFormat('#,##0.00', 'pt_BR');

String formatMoney(int cents) => _brl.format(cents / 100).replaceAll(' ', ' ');
String formatMoneyPlain(int cents) => _plain.format(cents / 100);

int centsFromDb(Object? v) {
  if (v == null) return 0;
  if (v is num) return (v * 100).round();
  final n = num.tryParse(v.toString());
  return n == null ? 0 : (n * 100).round();
}

/// Envia como string para o numeric do Postgres (sem erro de ponto flutuante).
String centsToDb(int cents) {
  final neg = cents < 0;
  final abs = cents.abs();
  return '${neg ? '-' : ''}${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

/// Aceita "1.234,56", "R$ 150", "150,5", "80".
int? parseMoney(String? input) {
  var s = (input ?? '').replaceAll(RegExp(r'[R$\s ]'), '');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  }
  final v = double.tryParse(s);
  if (v == null || v < 0) return null;
  return (v * 100).round();
}

/// Campo de valor: os dígitos digitados entram como centavos (caixa registradora).
class MoneyInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    if (digits.length > 11) digits = digits.substring(0, 11);
    final text = formatMoneyPlain(int.parse(digits));
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
