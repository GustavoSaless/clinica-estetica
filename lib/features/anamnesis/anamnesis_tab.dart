import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/anamnesis_template.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import 'anamnesis_history_page.dart';
import 'anamnesis_pdf.dart';
import 'question_card.dart';

class AnamnesisTab extends StatefulWidget {
  const AnamnesisTab({super.key, required this.patient, required this.dirty, required this.onSaved});
  final Patient patient;
  final ValueNotifier<bool> dirty;
  final VoidCallback onSaved;

  @override
  State<AnamnesisTab> createState() => _AnamnesisTabState();
}

class _AnamnesisTabState extends State<AnamnesisTab> with AutomaticKeepAliveClientMixin {
  Anamnesis? _anamnesis;
  Object? _error;
  bool _loading = true;
  bool _editing = false;
  bool _saving = false;
  bool _showMissing = false;

  Map<int, AnswerChoice?> _choices = {};
  final Map<int, TextEditingController> _details = {
    for (final q in anamnesisQuestions)
      if (q.detailLabel != null) q.number: TextEditingController(),
  };
  final _notes = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _details.values) {
      c.dispose();
    }
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final a = await const AnamnesisRepository().getByPatient(widget.patient.id!);
      if (!mounted) return;
      setState(() {
        _anamnesis = a;
        _resetDraft();
        _editing = a.isDraft;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _resetDraft() {
    final a = _anamnesis!;
    _choices = {for (final q in anamnesisQuestions) q.number: a.answers[q.number]?.choice};
    _details.forEach((n, c) => c.text = a.answers[n]?.detail ?? '');
    _notes.text = a.notes ?? '';
    _showMissing = false;
    widget.dirty.value = false;
  }

  Map<int, AnamnesisAnswer> _collect() => {
        for (final q in anamnesisQuestions)
          q.number: AnamnesisAnswer(choice: _choices[q.number], detail: _details[q.number]?.text ?? ''),
      };

  void _markDirty() {
    if (!widget.dirty.value) widget.dirty.value = true;
  }

  Future<void> _save({required bool finalize}) async {
    final a = _anamnesis!;
    final answers = _collect();
    if (finalize) {
      final missing = unansweredQuestions(answers);
      if (missing.isNotEmpty) {
        setState(() => _showMissing = true);
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Ficha incompleta'),
            content: Text(
              'Marque Sim ou Não em todas as perguntas antes de finalizar.\n\n'
              'Sem resposta: ${missing.join(', ')}.\n\n'
              'Você pode salvar como rascunho e continuar depois.',
            ),
            actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendi'))],
          ),
        );
        return;
      }
    }
    final unchanged = diffAnamnesis(
      before: a.answers,
      after: answers,
      notesBefore: a.notes,
      notesAfter: _notes.text,
    ).isEmpty;
    if (unchanged && !(finalize && a.isDraft)) {
      setState(() {
        _resetDraft();
        _editing = a.isDraft;
      });
      showSnack(context, 'Nenhuma alteração para salvar.');
      return;
    }
    setState(() => _saving = true);
    try {
      final updated = await const AnamnesisRepository().save(
        id: a.id,
        answers: answers,
        notes: _notes.text,
        finalize: finalize && a.isDraft,
      );
      if (!mounted) return;
      final msg = switch ((a.status, updated.status)) {
        (AnamnesisStatus.rascunho, AnamnesisStatus.finalizada) => 'Ficha salva e finalizada.',
        (AnamnesisStatus.rascunho, _) => 'Rascunho salvo.',
        _ => 'Alterações salvas. A versão anterior foi preservada no histórico.',
      };
      setState(() {
        _anamnesis = updated;
        _resetDraft();
        _editing = updated.isDraft;
      });
      showSnack(context, msg);
      widget.onSaved();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cancelEdit() async {
    if (widget.dirty.value) {
      final ok = await confirmDialog(context,
          title: 'Cancelar edição?',
          message: 'As alterações feitas agora serão descartadas.',
          confirmLabel: 'Descartar',
          cancelLabel: 'Continuar editando');
      if (!ok) return;
    }
    setState(() {
      _resetDraft();
      _editing = false;
    });
  }

  String get _fileName {
    final slug = widget.patient.fullName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9à-ú]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return 'anamnese-$slug.pdf';
  }

  Future<void> _view() async {
    final a = _anamnesis!;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Ficha de anamnese')),
        body: PdfPreview(
          build: (format) => buildAnamnesisPdf(widget.patient, a, format),
          pdfFileName: _fileName,
          canChangeOrientation: false,
          canChangePageFormat: false,
          canDebug: false,
        ),
      ),
    ));
  }

  Future<void> _export() async {
    try {
      final bytes = await buildAnamnesisPdf(widget.patient, _anamnesis!);
      await Printing.sharePdf(bytes: bytes, filename: _fileName);
    } catch (e) {
      if (mounted) showSnack(context, 'Não foi possível gerar o PDF.', error: true);
    }
  }

  Future<void> _print() async {
    try {
      await Printing.layoutPdf(
        name: _fileName,
        onLayout: (format) => buildAnamnesisPdf(widget.patient, _anamnesis!, format),
      );
    } catch (e) {
      if (mounted) showSnack(context, 'Não foi possível imprimir.', error: true);
    }
  }

  void _history() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AnamnesisHistoryPage(anamnesisId: _anamnesis!.id, patientName: widget.patient.fullName),
    ));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(error: _error!, onRetry: _load);
    final a = _anamnesis!;
    final current = _editing ? _collect() : a.answers;
    final answered = current.values.where((x) => x.choice != null).length;

    return Column(children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _summary(a, answered),
            const SizedBox(height: 16),
            for (final q in anamnesisQuestions)
              QuestionCard(
                key: ValueKey('q${q.number}'),
                question: q,
                answer: current[q.number],
                readOnly: !_editing,
                detailController: _details[q.number],
                highlightMissing: _showMissing,
                onChoice: (c) {
                  setState(() => _choices[q.number] = c);
                  _markDirty();
                },
                onDetailChanged: _markDirty,
              ),
            const SizedBox(height: 6),
            SectionCard(
              title: 'Observações da profissional',
              child: _editing
                  ? TextField(
                      controller: _notes,
                      minLines: 3,
                      maxLines: 8,
                      onChanged: (_) => _markDirty(),
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Observações gerais sobre a anamnese'),
                    )
                  : Text((a.notes ?? '').trim().isEmpty ? '—' : a.notes!),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
      if (_editing) _editBar(a),
    ]);
  }

  Widget _summary(Anamnesis a, int answered) {
    final info = <String>[
      '$answered de ${anamnesisQuestions.length} respondidas',
      if (a.finalizedAt != null) 'Finalizada em ${formatDateTime(a.finalizedAt)}',
      if (a.status == AnamnesisStatus.atualizada) 'Última alteração em ${formatDateTime(a.updatedAt)}',
      if (a.isDraft && a.updatedAt != null && a.updatedAt != a.createdAt)
        'Rascunho salvo em ${formatDateTime(a.updatedAt)}',
    ];
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Ficha de anamnese', style: heading(20))),
          AnamnesisStatusChip(a.status),
        ]),
        const SizedBox(height: 6),
        Text(info.join(' · '), style: const TextStyle(color: AppColors.muted, fontSize: 13)),
        if (_editing && !a.isDraft) ...[
          const SizedBox(height: 10),
          const Text('Editando respostas. As perguntas não podem ser alteradas.',
              style: TextStyle(color: AppColors.info, fontWeight: FontWeight.w600, fontSize: 13)),
        ],
        if (!_editing) ...[
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: () => setState(() => _editing = true),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Editar respostas'),
            ),
            OutlinedButton.icon(
                onPressed: _view, icon: const Icon(Icons.visibility_outlined, size: 18), label: const Text('Visualizar ficha')),
            OutlinedButton.icon(
                onPressed: _export, icon: const Icon(Icons.picture_as_pdf_outlined, size: 18), label: const Text('Exportar PDF')),
            OutlinedButton.icon(
                onPressed: _print, icon: const Icon(Icons.print_outlined, size: 18), label: const Text('Imprimir')),
            OutlinedButton.icon(
                onPressed: _history, icon: const Icon(Icons.history, size: 18), label: const Text('Histórico de versões')),
          ]),
        ] else if (a.isDraft) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            TextButton.icon(onPressed: _history, icon: const Icon(Icons.history, size: 18), label: const Text('Histórico')),
          ]),
        ],
      ]),
    );
  }

  Widget _editBar(Anamnesis a) {
    final spinner = const SizedBox(
        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white));
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: SafeArea(
        top: false,
        child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
          if (a.isDraft) ...[
            OutlinedButton.icon(
              onPressed: _saving ? null : () => _save(finalize: false),
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text('Salvar rascunho'),
            ),
            FilledButton.icon(
              onPressed: _saving ? null : () => _save(finalize: true),
              icon: _saving ? spinner : const Icon(Icons.verified_outlined, size: 18),
              label: const Text('Salvar e finalizar'),
            ),
          ] else ...[
            OutlinedButton(onPressed: _saving ? null : _cancelEdit, child: const Text('Cancelar edição')),
            FilledButton.icon(
              onPressed: _saving ? null : () => _save(finalize: false),
              icon: _saving ? spinner : const Icon(Icons.check, size: 18),
              label: const Text('Salvar alterações'),
            ),
          ],
        ]),
      ),
    );
  }
}
