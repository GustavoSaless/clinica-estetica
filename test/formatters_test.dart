import 'package:clinica_estetica/core/formatters.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  test('valida CPF', () {
    expect(isValidCpf('123.456.789-09'), isTrue);
    expect(isValidCpf('12345678909'), isTrue);
    expect(isValidCpf('12345678900'), isFalse);
    expect(isValidCpf('111.111.111-11'), isFalse);
    expect(isValidCpf('123'), isFalse);
  });

  test('formata e mascara CPF', () {
    expect(formatCpf('12345678909'), '123.456.789-09');
    expect(maskCpf('12345678909'), '***.456.789-**');
    expect(maskCpf(null), '—');
  });

  test('formata telefone fixo e celular', () {
    expect(formatPhone('1934567890'), '(19) 3456-7890');
    expect(formatPhone('19999998888'), '(19) 99999-8888');
  });

  test('máscara de digitação limita dígitos', () {
    final f = MaskedInputFormatter('###.###.###-##');
    final out = f.formatEditUpdate(TextEditingValue.empty, const TextEditingValue(text: '123456789099999'));
    expect(out.text, '123.456.789-09');
    final p = PhoneInputFormatter().formatEditUpdate(TextEditingValue.empty, const TextEditingValue(text: '19999998888'));
    expect(p.text, '(19) 99999-8888');
  });

  test('datas brasileiras', () {
    expect(parseBrDate('31/12/1990'), DateTime(1990, 12, 31));
    expect(parseBrDate('31/02/1990'), isNull);
    expect(parseBrDate('1990-12-31'), isNull);
    expect(formatDate(DateTime(2026, 1, 5)), '05/01/2026');
  });

  test('idade', () {
    expect(ageFrom(DateTime(1990, 12, 13), DateTime(2026, 12, 12)), 35);
    expect(ageFrom(DateTime(1990, 12, 12), DateTime(2026, 12, 12)), 36);
  });
}
