import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../data/anamnesis_template.dart';

/// Uma pergunta da ficha. O texto da pergunta é sempre somente leitura.
class QuestionCard extends StatelessWidget {
  const QuestionCard({
    super.key,
    required this.question,
    required this.answer,
    required this.readOnly,
    this.detailController,
    this.onChoice,
    this.onDetailChanged,
    this.highlightMissing = false,
  });

  final AnamnesisQuestion question;
  final AnamnesisAnswer? answer;
  final bool readOnly;
  final TextEditingController? detailController;
  final ValueChanged<AnswerChoice?>? onChoice;
  final VoidCallback? onDetailChanged;
  final bool highlightMissing;

  @override
  Widget build(BuildContext context) {
    final q = question;
    final selected = answer?.choice;
    final missing = highlightMissing && selected == null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: missing ? Colors.red.shade300 : AppColors.line, width: missing ? 1.5 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(8)),
            child: Text('${q.number}',
                style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(q.text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        if (readOnly) _readOnlyAnswer() else _editor(selected),
      ]),
    );
  }

  Widget _readOnlyAnswer() {
    final a = answer;
    final choice = a?.choice;
    final detail = a?.detail.trim() ?? '';
    final color = switch (choice) {
      AnswerChoice.sim => AppColors.primary,
      null => AppColors.muted,
      _ => AppColors.ink,
    };
    return Padding(
      padding: const EdgeInsets.only(left: 40),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(choice?.label ?? 'Não respondida',
            style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('${question.detailLabel ?? 'Detalhe'}: $detail'),
        ],
      ]),
    );
  }

  Widget _editor(AnswerChoice? selected) {
    final q = question;
    return Padding(
      padding: const EdgeInsets.only(left: 40),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in q.choices)
            ChoiceChip(
              label: Text(c.label),
              selected: selected == c,
              showCheckmark: true,
              selectedColor: AppColors.primarySoft,
              side: BorderSide(color: selected == c ? AppColors.primary : AppColors.line),
              labelStyle: TextStyle(
                  color: selected == c ? AppColors.primary : AppColors.ink, fontWeight: FontWeight.w600),
              // tocar de novo na opção marcada limpa a resposta
              onSelected: (on) => onChoice?.call(on ? c : null),
            ),
        ]),
        if (q.detailLabel != null && detailController != null) ...[
          const SizedBox(height: 12),
          TextField(
            controller: detailController,
            onChanged: (_) => onDetailChanged?.call(),
            keyboardType: switch (q.detailKind) {
              DetailKind.number => const TextInputType.numberWithOptions(decimal: true),
              DetailKind.date => TextInputType.datetime,
              DetailKind.text => TextInputType.text,
            },
            inputFormatters: q.detailKind == DetailKind.number
                ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
                : null,
            textCapitalization: TextCapitalization.sentences,
            maxLines: q.detailKind == DetailKind.text ? null : 1,
            decoration: InputDecoration(
              labelText: q.detailLabel,
              hintText: q.detailKind == DetailKind.date ? 'dd/mm/aaaa (ou mês/ano aproximado)' : null,
              isDense: true,
            ),
          ),
        ],
      ]),
    );
  }
}
