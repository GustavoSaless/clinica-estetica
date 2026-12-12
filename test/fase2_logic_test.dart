import 'package:clinica_estetica/core/calculator.dart';
import 'package:clinica_estetica/core/clinic_config.dart';
import 'package:clinica_estetica/core/money.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  group('Calculadora', () {
    test('soma de procedimentos do exemplo', () {
      expect(evaluateExpression('150+200+80'), 430);
    });
    test('precedência e operações', () {
      expect(evaluateExpression('2+3×4'), 14);
      expect(evaluateExpression('10−4÷2'), 8);
      expect(evaluateExpression('-5+2'), -3);
      expect(evaluateExpression('2,5×2'), 5);
    });
    test('porcentagem estilo celular', () {
      expect(evaluateExpression('200+10%'), closeTo(220, 1e-9));
      expect(evaluateExpression('200-10%'), closeTo(180, 1e-9));
      expect(evaluateExpression('200×10%'), closeTo(20, 1e-9));
      expect(evaluateExpression('50%'), closeTo(0.5, 1e-9));
    });
    test('erros', () {
      expect(() => evaluateExpression('5÷0'), throwsA(isA<CalcException>()));
      expect(() => evaluateExpression('5+'), throwsA(isA<CalcException>()));
    });
    test('formatação', () {
      expect(formatCalcNumber(430), '430');
      expect(formatCalcNumber(0.5), '0,5');
      expect(formatCalcNumber(1 / 3), '0,33333333');
    });
    test('parcelas e desconto', () {
      expect(splitCents(10000, 3), [3334, 3333, 3333]);
      expect(splitCents(43000, 2), [21500, 21500]);
      expect(applyDiscount(43000, percent: 10), 38700);
      expect(applyDiscount(43000, cents: 3000), 40000);
      expect(applyDiscount(1000, cents: 5000), 0);
    });
  });

  group('Dinheiro', () {
    test('parse e formatação', () {
      expect(parseMoney('1.234,56'), 123456);
      expect(parseMoney('R\$ 150'), 15000);
      expect(parseMoney('80,5'), 8050);
      expect(parseMoney(''), isNull);
      expect(formatMoney(43000), 'R\$ 430,00');
      expect(centsToDb(43005), '430.05');
      expect(centsFromDb(430.05), 43005);
      expect(centsFromDb('12.30'), 1230);
    });
    test('campo de valor digita em centavos', () {
      final out = MoneyInputFormatter().formatEditUpdate(TextEditingValue.empty, const TextEditingValue(text: '123456'));
      expect(out.text, '1.234,56');
    });
  });

  group('Horários livres', () {
    test('respeita ocupados, fechamento e duração', () {
      final day = DateTime(2030, 1, 10);
      final busy = [(DateTime(2030, 1, 10, 9), DateTime(2030, 1, 10, 10, 30))];
      final slots = freeSlots(day, busy, 60, now: DateTime(2030, 1, 1));
      expect(slots.first, DateTime(2030, 1, 10, 8));
      expect(slots.contains(DateTime(2030, 1, 10, 8, 30)), isFalse); // 8:30-9:30 conflita
      expect(slots.contains(DateTime(2030, 1, 10, 9, 30)), isFalse);
      expect(slots.contains(DateTime(2030, 1, 10, 10, 30)), isTrue);
      expect(slots.last, DateTime(2030, 1, 10, 19)); // termina às 20h
    });
    test('não mostra horários que já passaram', () {
      final day = DateTime(2030, 1, 10);
      final slots = freeSlots(day, const [], 30, now: DateTime(2030, 1, 10, 15, 10));
      expect(slots.first, DateTime(2030, 1, 10, 15, 30));
    });
  });
}
