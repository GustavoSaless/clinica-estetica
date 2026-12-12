import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';

class NotesTab extends StatefulWidget {
  const NotesTab({super.key, required this.patientId, required this.onChanged});
  final String patientId;
  final VoidCallback onChanged;

  @override
  State<NotesTab> createState() => _NotesTabState();
}

class _NotesTabState extends State<NotesTab> with AutomaticKeepAliveClientMixin {
  final _ctrl = TextEditingController();
  late Future<List<PatientNote>> _future = _fetch();
  bool _saving = false;

  @override
  bool get wantKeepAlive => true;

  Future<List<PatientNote>> _fetch() => const NotesRepository().list(widget.patientId);

  void _reload() => setState(() => _future = _fetch());

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _saving = true);
    try {
      await const NotesRepository().add(widget.patientId, text);
      _ctrl.clear();
      _reload();
      widget.onChanged();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(PatientNote n) async {
    final ctrl = TextEditingController(text: n.content);
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Editar observação'),
        content: SizedBox(
          width: 480,
          child: TextField(controller: ctrl, minLines: 3, maxLines: 8, autofocus: true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Salvar')),
        ],
      ),
    );
    ctrl.dispose();
    if (text == null || text.isEmpty || text == n.content) return;
    try {
      await const NotesRepository().update(n.id, text);
      _reload();
      if (mounted) showSnack(context, 'Observação atualizada. A versão anterior fica na auditoria.');
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListView(padding: const EdgeInsets.all(20), children: [
      SectionCard(
        title: 'Nova observação',
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          TextField(
            controller: _ctrl,
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Escreva uma observação sobre a paciente'),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _saving ? null : _add,
            icon: const Icon(Icons.add),
            label: const Text('Adicionar'),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      FutureBuilder<List<PatientNote>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
          }
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
          final notes = snap.data!;
          if (notes.isEmpty) {
            return const EmptyState(icon: Icons.sticky_note_2_outlined, message: 'Nenhuma observação registrada.');
          }
          return Column(children: [
            for (final n in notes)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SectionCard(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SelectableText(n.content),
                        const SizedBox(height: 8),
                        Text(
                          '${n.createdByName} · ${formatDateTime(n.createdAt)}'
                          '${n.wasEdited ? ' · editada em ${formatDateTime(n.updatedAt)}' : ''}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                        ),
                      ]),
                    ),
                    IconButton(
                        tooltip: 'Editar', icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => _edit(n)),
                  ]),
                ),
              ),
          ]);
        },
      ),
    ]);
  }
}
