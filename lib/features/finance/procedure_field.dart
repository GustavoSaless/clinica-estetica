import 'package:flutter/material.dart';

import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';
import 'procedures_page.dart';

/// Escolha de procedimento do catálogo, ou digitação livre ("Outro").
class ProcedureField extends StatefulWidget {
  const ProcedureField({
    super.key,
    required this.initialName,
    this.initialProcedureId,
    required this.onChanged,
    this.errorText,
  });

  final String initialName;
  final String? initialProcedureId;
  final void Function(Procedure? procedure, String name) onChanged;
  final String? errorText;

  @override
  State<ProcedureField> createState() => _ProcedureFieldState();
}

class _ProcedureFieldState extends State<ProcedureField> {
  static const _other = '__outro__';
  List<Procedure> _catalog = const [];
  bool _loading = true;
  String? _selected;
  late final _name = TextEditingController(text: widget.initialName);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await const ProceduresRepository().list();
      if (!mounted) return;
      setState(() {
        _catalog = list;
        _loading = false;
        if (_selected == null) {
          final match = list.where((p) =>
              p.id == widget.initialProcedureId ||
              (widget.initialName.isNotEmpty && p.name.toLowerCase() == widget.initialName.toLowerCase()));
          _selected = match.isNotEmpty ? match.first.id : (widget.initialName.isNotEmpty || list.isEmpty ? _other : null);
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _selected = _other;
        });
      }
    }
  }

  Future<void> _manage() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProceduresPage()));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LinearProgressIndicator();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DropdownButtonFormField<String>(
        initialValue: _selected,
        isExpanded: true,
        decoration: InputDecoration(labelText: 'Procedimento *', errorText: _selected == _other ? null : widget.errorText),
        items: [
          for (final p in _catalog)
            DropdownMenuItem(value: p.id, child: Text(p.name, overflow: TextOverflow.ellipsis)),
          const DropdownMenuItem(value: _other, child: Text('Outro (digitar)')),
        ],
        onChanged: (v) {
          setState(() => _selected = v);
          if (v == _other) {
            widget.onChanged(null, _name.text);
          } else {
            final p = _catalog.firstWhere((x) => x.id == v);
            _name.text = p.name;
            widget.onChanged(p, p.name);
          }
        },
      ),
      if (_selected == _other) ...[
        const SizedBox(height: 10),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: 'Nome do procedimento *', errorText: widget.errorText),
          onChanged: (v) => widget.onChanged(null, v),
        ),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _manage,
          icon: const Icon(Icons.tune, size: 16),
          label: Text(_catalog.isEmpty ? 'Cadastrar procedimentos com preço e duração' : 'Gerenciar procedimentos'),
        ),
      ),
    ]);
  }
}
