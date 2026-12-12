import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

String digitsOnly(String? s) => (s ?? '').replaceAll(RegExp(r'\D'), '');

String? nullIfBlank(String? s) {
  final t = s?.trim() ?? '';
  return t.isEmpty ? null : t;
}

bool isValidCpf(String input) {
  final c = digitsOnly(input);
  if (c.length != 11 || RegExp(r'^(\d)\1{10}$').hasMatch(c)) return false;
  int check(int len) {
    var sum = 0;
    for (var i = 0; i < len; i++) {
      sum += int.parse(c[i]) * (len + 1 - i);
    }
    final r = (sum * 10) % 11;
    return r == 10 ? 0 : r;
  }

  return check(9) == int.parse(c[9]) && check(10) == int.parse(c[10]);
}

bool isValidEmail(String s) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s.trim());

String applyMask(String digits, String mask) {
  final buf = StringBuffer();
  var di = 0;
  for (var i = 0; i < mask.length && di < digits.length; i++) {
    if (mask[i] == '#') {
      buf.write(digits[di++]);
    } else {
      buf.write(mask[i]);
    }
  }
  return buf.toString();
}

String formatCpf(String? cpf) {
  final d = digitsOnly(cpf);
  return d.length == 11 ? applyMask(d, '###.###.###-##') : d;
}

/// Exibe só o miolo do CPF: ***.456.789-**
String maskCpf(String? cpf) {
  final d = digitsOnly(cpf);
  if (d.length != 11) return '—';
  return '***.${d.substring(3, 6)}.${d.substring(6, 9)}-**';
}

String phoneMaskFor(int length) =>
    length <= 10 ? '(##) ####-####' : '(##) #####-####';

String formatPhone(String? phone) {
  final d = digitsOnly(phone);
  if (d.isEmpty) return '';
  return applyMask(d, phoneMaskFor(d.length));
}

class MaskedInputFormatter extends TextInputFormatter {
  MaskedInputFormatter(this.mask);
  final String mask;

  int get maxDigits => '#'.allMatches(mask).length;

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = digitsOnly(newValue.text);
    if (digits.length > maxDigits) digits = digits.substring(0, maxDigits);
    final text = applyMask(digits, mask);
    return TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

class PhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = digitsOnly(newValue.text);
    if (digits.length > 11) digits = digits.substring(0, 11);
    final text = applyMask(digits, phoneMaskFor(digits.length));
    return TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

final cpfInputFormatter = MaskedInputFormatter('###.###.###-##');
final dateInputFormatter = MaskedInputFormatter('##/##/####');

final _brDate = DateFormat('dd/MM/yyyy', 'pt_BR');
final _brDateTime = DateFormat("dd/MM/yyyy 'às' HH:mm", 'pt_BR');
final _isoDate = DateFormat('yyyy-MM-dd');

DateTime? parseBrDate(String? s) {
  final t = s?.trim() ?? '';
  if (!RegExp(r'^\d{2}/\d{2}/\d{4}$').hasMatch(t)) return null;
  try {
    return DateFormat('dd/MM/yyyy').parseStrict(t);
  } catch (_) {
    return null;
  }
}

String formatDate(DateTime? d) => d == null ? '—' : _brDate.format(d.toLocal());
String formatDateTime(DateTime? d) =>
    d == null ? '—' : _brDateTime.format(d.toLocal());
String isoDate(DateTime d) => _isoDate.format(d);

int? ageFrom(DateTime? birth, [DateTime? today]) {
  if (birth == null) return null;
  final now = today ?? DateTime.now();
  var age = now.year - birth.year;
  if (now.month < birth.month ||
      (now.month == birth.month && now.day < birth.day)) {
    age--;
  }
  return age;
}
