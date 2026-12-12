import 'package:clinica_estetica/data/anamnesis_template.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Modelo oficial da anamnese', () {
    test('tem exatamente 31 perguntas, numeradas em ordem', () {
      expect(anamnesisQuestions.length, 31);
      for (var i = 0; i < anamnesisQuestions.length; i++) {
        expect(anamnesisQuestions[i].number, i + 1);
      }
    });

    test('textos fixos conferem com o modelo da clínica', () {
      expect(questionByNumber(1)!.text, 'Possui algum tipo de alergia?');
      expect(questionByNumber(15)!.text, 'Faz uso de isotretinoína (Roacutan® ou genéricos)?');
      expect(questionByNumber(18)!.text, 'Diabetes está controlada?');
      expect(questionByNumber(31)!.text, 'Possui uma boa alimentação?');
    });

    test('"Não sabe" existe só na pergunta 18', () {
      final withNaoSabe = anamnesisQuestions.where((q) => q.allowsNaoSabe).map((q) => q.number);
      expect(withNaoSabe, [18]);
    });

    test('campos de especificação nas perguntas certas', () {
      final withDetail = anamnesisQuestions.where((q) => q.detailLabel != null).map((q) => q.number).toList();
      expect(withDetail, [1, 6, 7, 8, 10, 11, 15, 19, 20, 21, 22, 25, 30]);
      expect(questionByNumber(25)!.detailLabel, 'Horas por noite');
      expect(questionByNumber(22)!.detailLabel, 'Frequência');
    });
  });

  group('Respostas', () {
    test('ida e volta em JSON preserva respostas e descarta vazias', () {
      final answers = {
        1: const AnamnesisAnswer(choice: AnswerChoice.sim, detail: ' dipirona '),
        2: const AnamnesisAnswer(choice: AnswerChoice.nao),
        3: const AnamnesisAnswer(),
        18: const AnamnesisAnswer(choice: AnswerChoice.naoSabe),
      };
      final json = answersToJson(answers);
      expect(json.keys, ['1', '2', '18']);
      expect(json['1'], {'resposta': 'sim', 'detalhe': 'dipirona'});
      final back = parseAnswers(json);
      expect(back[1]!.detail, 'dipirona');
      expect(back[18]!.choice, AnswerChoice.naoSabe);
      expect(back.containsKey(3), isFalse);
    });

    test('ignora chaves fora do modelo', () {
      final parsed = parseAnswers({'0': {'resposta': 'sim'}, '32': {'resposta': 'sim'}, 'x': {}});
      expect(parsed, isEmpty);
    });

    test('lista perguntas sem resposta', () {
      final answers = {for (var i = 1; i <= 31; i++) i: const AnamnesisAnswer(choice: AnswerChoice.nao)};
      expect(unansweredQuestions(answers), isEmpty);
      answers.remove(7);
      answers[9] = const AnamnesisAnswer(detail: 'só texto');
      expect(unansweredQuestions(answers), [7, 9]);
    });

    test('diff mostra antes/depois só do que mudou', () {
      final before = {1: const AnamnesisAnswer(choice: AnswerChoice.sim, detail: 'dipirona')};
      final after = {
        1: const AnamnesisAnswer(choice: AnswerChoice.sim, detail: 'dipirona e látex'),
        2: const AnamnesisAnswer(choice: AnswerChoice.nao),
      };
      final changes = diffAnamnesis(before: before, after: after, notesBefore: null, notesAfter: '  ');
      expect(changes.length, 2);
      expect(changes[0].before, 'Sim — Especifique: dipirona');
      expect(changes[0].after, 'Sim — Especifique: dipirona e látex');
      expect(changes[1].before, 'Não respondida');
      expect(changes[1].after, 'Não');
    });

    test('diff vazio quando só muda espaço em branco', () {
      final a = {1: const AnamnesisAnswer(choice: AnswerChoice.sim, detail: 'x')};
      final b = {1: const AnamnesisAnswer(choice: AnswerChoice.sim, detail: ' x ')};
      expect(diffAnamnesis(before: a, after: b, notesBefore: 'n', notesAfter: 'n ').isEmpty, isTrue);
    });
  });
}
