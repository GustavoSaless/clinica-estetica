/// MODELO OFICIAL DA ANAMNESE — fixo para todas as pacientes.
///
/// Não edite textos, ordem ou quantidade sem criar uma nova versão do
/// modelo (anamnesisTemplateVersion) e uma migration correspondente: o
/// banco aceita somente as chaves 1..31, e a opção "Não sabe" só na 18.
library;

enum DetailKind { text, date, number }

enum AnswerChoice {
  sim('sim', 'Sim'),
  nao('nao', 'Não'),
  naoSabe('nao_sabe', 'Não sabe');

  const AnswerChoice(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static AnswerChoice? fromDb(Object? v) {
    for (final c in values) {
      if (c.dbValue == v) return c;
    }
    return null;
  }
}

class AnamnesisQuestion {
  const AnamnesisQuestion(
    this.number,
    this.text, {
    this.detailLabel,
    this.detailKind = DetailKind.text,
    this.allowsNaoSabe = false,
  });

  final int number;
  final String text;
  final String? detailLabel;
  final DetailKind detailKind;
  final bool allowsNaoSabe;

  List<AnswerChoice> get choices => allowsNaoSabe
      ? const [AnswerChoice.sim, AnswerChoice.nao, AnswerChoice.naoSabe]
      : const [AnswerChoice.sim, AnswerChoice.nao];
}

const int anamnesisTemplateVersion = 1;

const List<AnamnesisQuestion> anamnesisQuestions = [
  AnamnesisQuestion(1, 'Possui algum tipo de alergia?', detailLabel: 'Especifique'),
  AnamnesisQuestion(2, 'Alterações cardíacas?'),
  AnamnesisQuestion(3, 'Portador(a) de marcapasso?'),
  AnamnesisQuestion(4, 'Possui prótese corporal/facial?'),
  AnamnesisQuestion(5, 'Tem epilepsia/convulsões?'),
  AnamnesisQuestion(6, 'Já teve câncer ou doenças graves?', detailLabel: 'Especifique'),
  AnamnesisQuestion(7, 'Gestante ou amamentando?', detailLabel: 'Especifique'),
  AnamnesisQuestion(8, 'Utiliza anticoncepcional?', detailLabel: 'Qual?'),
  AnamnesisQuestion(9, 'Alteração hormonal?'),
  AnamnesisQuestion(10, 'Uso atual de medicamentos?', detailLabel: 'Quais?'),
  AnamnesisQuestion(11, 'Alguma cirurgia recentemente?',
      detailLabel: 'Data', detailKind: DetailKind.date),
  AnamnesisQuestion(12, 'Hipotireoidismo?'),
  AnamnesisQuestion(13, 'Hipertireoidismo?'),
  AnamnesisQuestion(14, 'Alteração de pressão?'),
  AnamnesisQuestion(15, 'Faz uso de isotretinoína (Roacutan® ou genéricos)?',
      detailLabel: 'Data', detailKind: DetailKind.date),
  AnamnesisQuestion(16, 'Possui diabetes?'),
  AnamnesisQuestion(17, 'Faz uso de insulina?'),
  AnamnesisQuestion(18, 'Diabetes está controlada?', allowsNaoSabe: true),
  AnamnesisQuestion(19, 'Tem histórico de herpes?',
      detailLabel: 'Data', detailKind: DetailKind.date),
  AnamnesisQuestion(20, 'Tratamentos estéticos anteriores?',
      detailLabel: 'Data', detailKind: DetailKind.date),
  AnamnesisQuestion(21, 'Cremes, loções faciais ou ácidos?', detailLabel: 'Especifique'),
  AnamnesisQuestion(22, 'Exposição ao sol?', detailLabel: 'Frequência'),
  AnamnesisQuestion(23, 'Utiliza filtro solar?'),
  AnamnesisQuestion(24, 'Utiliza lente de contato?'),
  AnamnesisQuestion(25, 'Boa qualidade do sono?',
      detailLabel: 'Horas por noite', detailKind: DetailKind.number),
  AnamnesisQuestion(26, 'Funcionamento intestinal regular?'),
  AnamnesisQuestion(27, 'Ingestão frequente de água?'),
  AnamnesisQuestion(28, 'Ingere bebida alcoólica?'),
  AnamnesisQuestion(29, 'Fumante?'),
  AnamnesisQuestion(30, 'Pratica atividade física?', detailLabel: 'Especifique'),
  AnamnesisQuestion(31, 'Possui uma boa alimentação?'),
];

AnamnesisQuestion? questionByNumber(int n) =>
    (n >= 1 && n <= anamnesisQuestions.length) ? anamnesisQuestions[n - 1] : null;

class AnamnesisAnswer {
  const AnamnesisAnswer({this.choice, this.detail = ''});

  final AnswerChoice? choice;
  final String detail;

  bool get isEmpty => choice == null && detail.trim().isEmpty;

  AnamnesisAnswer copyWith({AnswerChoice? choice, bool clearChoice = false, String? detail}) =>
      AnamnesisAnswer(
        choice: clearChoice ? null : (choice ?? this.choice),
        detail: detail ?? this.detail,
      );

  factory AnamnesisAnswer.fromJson(Object? json) {
    if (json is! Map) return const AnamnesisAnswer();
    return AnamnesisAnswer(
      choice: AnswerChoice.fromDb(json['resposta']),
      detail: (json['detalhe'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'resposta': choice?.dbValue,
        if (detail.trim().isNotEmpty) 'detalhe': detail.trim(),
      };

  @override
  bool operator ==(Object other) =>
      other is AnamnesisAnswer &&
      other.choice == choice &&
      other.detail.trim() == detail.trim();

  @override
  int get hashCode => Object.hash(choice, detail.trim());
}

Map<int, AnamnesisAnswer> parseAnswers(Object? json) {
  final out = <int, AnamnesisAnswer>{};
  if (json is Map) {
    json.forEach((k, v) {
      final n = int.tryParse(k.toString());
      if (n != null && questionByNumber(n) != null) {
        final a = AnamnesisAnswer.fromJson(v);
        if (!a.isEmpty) out[n] = a;
      }
    });
  }
  return out;
}

Map<String, dynamic> answersToJson(Map<int, AnamnesisAnswer> answers) {
  final out = <String, dynamic>{};
  final keys = answers.keys.toList()..sort();
  for (final k in keys) {
    final a = answers[k]!;
    if (questionByNumber(k) != null && !a.isEmpty) out['$k'] = a.toJson();
  }
  return out;
}

List<int> unansweredQuestions(Map<int, AnamnesisAnswer> answers) => [
      for (final q in anamnesisQuestions)
        if (answers[q.number]?.choice == null) q.number,
    ];

String describeAnswer(AnamnesisQuestion q, AnamnesisAnswer? a) {
  if (a == null || a.isEmpty) return 'Não respondida';
  final parts = <String>[
    if (a.choice != null) a.choice!.label else 'Sem opção marcada',
    if (a.detail.trim().isNotEmpty) '${q.detailLabel ?? 'Detalhe'}: ${a.detail.trim()}',
  ];
  return parts.join(' — ');
}

class AnswerChange {
  const AnswerChange({required this.label, required this.before, required this.after});
  final String label;
  final String before;
  final String after;
}

List<AnswerChange> diffAnamnesis({
  required Map<int, AnamnesisAnswer> before,
  required Map<int, AnamnesisAnswer> after,
  String? notesBefore,
  String? notesAfter,
}) {
  final changes = <AnswerChange>[];
  for (final q in anamnesisQuestions) {
    final b = before[q.number];
    final a = after[q.number];
    final bEmpty = b == null || b.isEmpty;
    final aEmpty = a == null || a.isEmpty;
    if (bEmpty && aEmpty) continue;
    if (b != a) {
      changes.add(AnswerChange(
        label: '${q.number}. ${q.text}',
        before: describeAnswer(q, b),
        after: describeAnswer(q, a),
      ));
    }
  }
  final nb = (notesBefore ?? '').trim();
  final na = (notesAfter ?? '').trim();
  if (nb != na) {
    changes.add(AnswerChange(
      label: 'Observações gerais',
      before: nb.isEmpty ? '—' : nb,
      after: na.isEmpty ? '—' : na,
    ));
  }
  return changes;
}
