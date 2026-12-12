import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/ui.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import 'patient_form_page.dart';

Future<Patient?> pickPatient(BuildContext context) =>
    showDialog<Patient>(context: context, builder: (_) => const _PatientPickerDialog());

class _PatientPickerDialog extends StatefulWidget {
  const _PatientPickerDialog();

  @override
  State<_PatientPickerDialog> createState() => _PatientPickerDialogState();
}

class _PatientPickerDialogState extends State<_PatientPickerDialog> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<Patient> _results = const [];
  bool _loading = true;
  Object? _error;
  int _req = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final id = ++_req;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await const PatientRepository().searchByName(_ctrl.text);
      if (!mounted || id != _req) return;
      setState(() {
        _results = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || id != _req) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Selecionar paciente'),
      content: SizedBox(
        width: 460,
        height: 420,
        child: Column(children: [
          TextField(
            controller: _ctrl,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Buscar pelo nome', prefixIcon: Icon(Icons.search)),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), _run);
            },
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? ErrorView(error: _error!, onRetry: _run)
                    : _results.isEmpty
                        ? const EmptyState(icon: Icons.person_search_outlined, message: 'Nenhuma paciente encontrada.')
                        : ListView.builder(
                            itemCount: _results.length,
                            itemBuilder: (_, i) {
                              final p = _results[i];
                              return ListTile(
                                leading: InitialsAvatar(p.fullName, radius: 17),
                                title: Text(p.fullName),
                                subtitle: Text('Cadastrada em ${formatDate(p.createdAt)}'),
                                onTap: () => Navigator.pop(context, p),
                              );
                            },
                          ),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar'))],
    );
  }
}

/// Campo de paciente para formulários (agenda, atendimento).
/// Permite escolher uma paciente cadastrada ou cadastrar na hora.
class PatientSelectorField extends StatelessWidget {
  const PatientSelectorField({super.key, required this.patient, required this.onChanged, this.locked = false, this.error});
  final Patient? patient;
  final ValueChanged<Patient> onChanged;
  final bool locked;
  final String? error;

  Future<void> _pick(BuildContext context) async {
    final p = await pickPatient(context);
    if (p != null) onChanged(p);
  }

  Future<void> _create(BuildContext context) async {
    final p = await Navigator.of(context).push<Patient>(
      MaterialPageRoute(builder: (_) => const PatientFormPage(returnOnCreate: true)),
    );
    if (p != null) onChanged(p);
  }

  @override
  Widget build(BuildContext context) {
    final p = patient;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Paciente *', style: TextStyle(color: Color(0xFF8A7F82), fontSize: 13)),
      const SizedBox(height: 6),
      if (p != null)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFECE6E3)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(children: [
            InitialsAvatar(p.fullName, radius: 17),
            const SizedBox(width: 10),
            Expanded(child: Text(p.fullName, style: const TextStyle(fontWeight: FontWeight.w600))),
            if (!locked) TextButton(onPressed: () => _pick(context), child: const Text('Trocar')),
          ]),
        )
      else
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            onPressed: () => _pick(context),
            icon: const Icon(Icons.search, size: 18),
            label: const Text('Selecionar paciente'),
          ),
          OutlinedButton.icon(
            onPressed: () => _create(context),
            icon: const Icon(Icons.person_add_alt, size: 18),
            label: const Text('Cadastrar nova'),
          ),
        ]),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(error!, style: TextStyle(color: Colors.red.shade700, fontSize: 12.5)),
        ),
    ]);
  }
}
