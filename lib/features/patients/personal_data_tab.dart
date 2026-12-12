import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/restricted_access.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/models.dart';
import 'patient_form_page.dart';

class PersonalDataTab extends StatefulWidget {
  const PersonalDataTab({super.key, required this.patient, required this.onChanged});
  final Patient patient;
  final VoidCallback onChanged;

  @override
  State<PersonalDataTab> createState() => _PersonalDataTabState();
}

class _PersonalDataTabState extends State<PersonalDataTab> {
  bool _revealed = false;

  bool get _showFull => _revealed && RestrictedAccess.isUnlocked;

  Future<void> _reveal() async {
    final ok = await RestrictedAccess.ensureUnlocked(context);
    if (ok && mounted) setState(() => _revealed = true);
  }

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<Patient>(
      MaterialPageRoute(builder: (_) => PatientFormPage(patient: widget.patient)),
    );
    if (updated != null) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.patient;
    String phoneText(String? v) {
      if (v == null || v.isEmpty) return '—';
      final f = formatPhone(v);
      return _showFull ? f : '${f.substring(0, f.length - 4)}****';
    }

    final rows = <(String, String)>[
      ('Nome completo', p.fullName),
      ('Data de nascimento', p.birthDate == null ? '—' : '${formatDate(p.birthDate)}  (${p.age} anos)'),
      ('CPF', p.cpf == null ? '—' : (_showFull ? formatCpf(p.cpf) : maskCpf(p.cpf))),
      ('Telefone', phoneText(p.phone)),
      ('WhatsApp', phoneText(p.whatsapp)),
      ('E-mail', p.email ?? '—'),
      ('Endereço', p.address ?? '—'),
      ('Data de cadastro', formatDateTime(p.createdAt)),
    ];

    return ListView(padding: const EdgeInsets.all(20), children: [
      SectionCard(
        title: 'Dados pessoais',
        trailing: Wrap(spacing: 4, children: [
          if (!_showFull && (p.cpf != null || p.phone != null || p.whatsapp != null))
            TextButton.icon(
                onPressed: _reveal,
                icon: const Icon(Icons.lock_outline, size: 18),
                label: const Text('Mostrar dados')),
          TextButton.icon(
              onPressed: _edit, icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Editar')),
        ]),
        child: Column(children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: LayoutBuilder(builder: (context, c) {
                final label = Text(r.$1, style: const TextStyle(color: AppColors.muted, fontSize: 13));
                final value = SelectableText(r.$2, style: const TextStyle(fontSize: 15));
                if (c.maxWidth < 480) {
                  return Column(crossAxisAlignment: CrossAxisAlignment.start,
                      children: [label, const SizedBox(height: 2), value]);
                }
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 170, child: label),
                  Expanded(child: value),
                ]);
              }),
            ),
        ]),
      ),
    ]);
  }
}
