import 'package:flutter/material.dart';

import 'patient_form_page.dart';
import 'patient_picker.dart';
import 'patient_record_page.dart';

/// Índices das abas do prontuário.
class RecordTabs {
  static const personal = 0;
  static const anamnesis = 1;
  static const photos = 2;
  static const sessions = 3;
  static const procedures = 4;
  static const finance = 5;
  static const appointments = 6;
  static const notes = 7;
  static const timeline = 8;
  static const count = 9;
}

Future<void> openPatientRecord(BuildContext context, String patientId,
    {int initialTab = RecordTabs.personal}) {
  return Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => PatientRecordPage(patientId: patientId, initialTab: initialTab),
  ));
}

/// Abre o cadastro; ao salvar, segue direto para a ficha de anamnese.
Future<void> openNewPatient(BuildContext context) {
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PatientFormPage()));
}

/// "Nova anamnese": a ficha nasce junto com o cadastro, então o atalho
/// leva à ficha de uma paciente existente ou a um novo cadastro.
Future<void> openAnamnesisShortcut(BuildContext context) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('A ficha de anamnese é criada automaticamente no cadastro de cada paciente.'),
        ),
        ListTile(
          leading: const Icon(Icons.person_add_alt),
          title: const Text('Nova paciente'),
          subtitle: const Text('Cadastrar e preencher a ficha em seguida'),
          onTap: () => Navigator.pop(c, 'new'),
        ),
        ListTile(
          leading: const Icon(Icons.search),
          title: const Text('Paciente já cadastrada'),
          subtitle: const Text('Abrir a ficha de uma paciente'),
          onTap: () => Navigator.pop(c, 'existing'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (!context.mounted || choice == null) return;
  if (choice == 'new') return openNewPatient(context);
  final patient = await pickPatient(context);
  if (patient?.id != null && context.mounted) {
    await openPatientRecord(context, patient!.id!, initialTab: RecordTabs.anamnesis);
  }
}
