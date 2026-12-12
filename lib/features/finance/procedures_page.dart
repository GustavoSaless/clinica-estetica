import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';

/// Catálogo de procedimentos com preço e duração padrão.
class ProceduresPage extends StatefulWidget {
  const ProceduresPage({super.key});

  @override
  State<ProceduresPage> createState() => _ProceduresPageState();
}

class _ProceduresPageState extends State<ProceduresPage> {
  late Future<List<Procedure>> _future = _fetch();

  Future<List<Procedure>> _fetch() => const ProceduresRepository().list(activeOnly: false);
  void _reload() => setState(() => _future = _fetch());

  Future<void> _edit([Procedure? p]) async {
    final saved = await showDialog<Procedure>(context: context, builder: (_) => _ProcedureDialog(procedure: p));
    if (saved == null) return;
    try {
      await const ProceduresRepository().save(saved);
      _reload();
      if (mounted) showSnack(context, 'Procedimento salvo.');
    } catch (e) {
      if (mounted) {
        final msg = friendlyError(e).contains('duplicado') ? 'Já existe um procedimento com esse nome.' : friendlyError(e);
        showSnack(context, msg, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Procedimentos'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.add),
        label: const Text('Novo procedimento'),
      ),
      body: FutureBuilder<List<Procedure>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
          final list = snap.data!;
          return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 100), children: [
            ContentWidth(
              maxWidth: 760,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('O preço e a duração preenchem a agenda e o atendimento automaticamente; dá para ajustar em cada caso.',
                    style: TextStyle(color: AppColors.muted)),
                const SizedBox(height: 14),
                if (list.isEmpty)
                  const SectionCard(child: EmptyState(icon: Icons.spa_outlined, message: 'Nenhum procedimento cadastrado.'))
                else
                  for (final p in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: AppColors.surface,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
                        child: ListTile(
                          title: Text(p.name,
                              style: TextStyle(fontWeight: FontWeight.w600, color: p.active ? AppColors.ink : AppColors.muted)),
                          subtitle: Text('${formatMoney(p.defaultPriceCents)} · ${fmtDuration(p.defaultDurationMin)}'
                              '${p.active ? '' : ' · inativo'}'),
                          trailing: const Icon(Icons.edit_outlined),
                          onTap: () => _edit(p),
                        ),
                      ),
                    ),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}

class _ProcedureDialog extends StatefulWidget {
  const _ProcedureDialog({this.procedure});
  final Procedure? procedure;

  @override
  State<_ProcedureDialog> createState() => _ProcedureDialogState();
}

class _ProcedureDialogState extends State<_ProcedureDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.procedure?.name);
  late final _price = TextEditingController(
      text: widget.procedure == null ? '' : formatMoneyPlain(widget.procedure!.defaultPriceCents));
  late int _duration = widget.procedure?.defaultDurationMin ?? 60;
  late bool _active = widget.procedure?.active ?? true;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const durations = [15, 20, 30, 40, 45, 60, 75, 90, 120, 150, 180, 240];
    return AlertDialog(
      title: Text(widget.procedure == null ? 'Novo procedimento' : 'Editar procedimento'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome *'),
              validator: (v) => (v == null || v.trim().length < 2) ? 'Informe o nome' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _price,
              keyboardType: TextInputType.number,
              inputFormatters: [MoneyInputFormatter()],
              decoration: const InputDecoration(labelText: 'Preço padrão', prefixText: 'R\$ '),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: durations.contains(_duration) ? _duration : 60,
              decoration: const InputDecoration(labelText: 'Duração padrão'),
              items: [for (final d in durations) DropdownMenuItem(value: d, child: Text(fmtDuration(d)))],
              onChanged: (v) => _duration = v ?? 60,
            ),
            if (widget.procedure != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                title: const Text('Ativo (aparece na agenda e no atendimento)'),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(
              context,
              Procedure(
                id: widget.procedure?.id,
                name: _name.text,
                defaultPriceCents: parseMoney(_price.text) ?? 0,
                defaultDurationMin: _duration,
                active: _active,
              ),
            );
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
