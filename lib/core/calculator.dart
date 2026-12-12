/// Avaliador da calculadora: + − × ÷ e %, com precedência.
/// Porcentagem como nas calculadoras de celular:
///   200 + 10%  = 220      200 − 10% = 180
///   200 × 10%  = 20       50%       = 0,5
class CalcException implements Exception {
  CalcException(this.message);
  final String message;
  @override
  String toString() => message;
}

double evaluateExpression(String input) {
  final s = input
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('−', '-')
      .replaceAll(',', '.')
      .replaceAll(' ', '');
  if (s.isEmpty) return 0;
  final p = _Parser(s);
  final v = p.expr();
  if (p.i != s.length) throw CalcException('Expressão inválida');
  if (v.isNaN || v.isInfinite) throw CalcException('Resultado inválido');
  return v;
}

class _Parser {
  _Parser(this.s);
  final String s;
  int i = 0;

  String? get _peek => i < s.length ? s[i] : null;

  double expr() {
    var (v, pct) = term();
    var acc = pct ? v / 100 : v;
    while (_peek == '+' || _peek == '-') {
      final op = s[i++];
      final (t, tp) = term();
      final rhs = tp ? acc * t / 100 : t;
      acc = op == '+' ? acc + rhs : acc - rhs;
    }
    return acc;
  }

  (double, bool) term() {
    final (first, firstPct) = factor();
    if (_peek != '*' && _peek != '/') return (first, firstPct);
    var v = firstPct ? first / 100 : first;
    while (_peek == '*' || _peek == '/') {
      final op = s[i++];
      final (f, fp) = factor();
      final rhs = fp ? f / 100 : f;
      if (op == '*') {
        v *= rhs;
      } else {
        if (rhs == 0) throw CalcException('Não é possível dividir por zero');
        v /= rhs;
      }
    }
    return (v, false);
  }

  (double, bool) factor() {
    if (_peek == '-') {
      i++;
      final (v, p) = factor();
      return (-v, p);
    }
    final start = i;
    while (i < s.length && RegExp(r'[0-9.]').hasMatch(s[i])) {
      i++;
    }
    if (start == i) throw CalcException('Expressão incompleta');
    final n = double.tryParse(s.substring(start, i));
    if (n == null) throw CalcException('Número inválido');
    if (_peek == '%') {
      i++;
      return (n, true);
    }
    return (n, false);
  }
}

/// Formata o resultado no padrão brasileiro, até 8 casas.
String formatCalcNumber(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e15) {
    return v.toStringAsFixed(0).replaceAll('.', ',');
  }
  var t = v.toStringAsFixed(8);
  t = t.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return t.replaceAll('.', ',');
}

/// Divide [total] em [n] parcelas em centavos; a diferença fica na primeira.
List<int> splitCents(int total, int n) {
  if (n <= 0) return const [];
  final base = total ~/ n;
  final rest = total - base * n;
  return [for (var k = 0; k < n; k++) k == 0 ? base + rest : base];
}

int applyDiscount(int total, {double percent = 0, int cents = 0}) {
  final pct = (total * percent / 100).round();
  final r = total - pct - cents;
  return r < 0 ? 0 : r;
}
