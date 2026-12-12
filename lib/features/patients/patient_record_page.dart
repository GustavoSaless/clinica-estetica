import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import '../anamnesis/anamnesis_tab.dart';
import '../photos/photos_tab.dart';
import 'navigation.dart';
import 'notes_tab.dart';
import 'record_phase2_tabs.dart';
import 'personal_data_tab.dart';
import 'timeline_tab.dart';

/// Prontuário digital individual.
class PatientRecordPage extends StatefulWidget {
  const PatientRecordPage({super.key, required this.patientId, this.initialTab = 0});
  final String patientId;
  final int initialTab;

  @override
  State<PatientRecordPage> createState() => _PatientRecordPageState();
}

class _PatientRecordPageState extends State<PatientRecordPage> {
  Patient? _patient;
  AnamnesisStatus? _status;
  Object? _error;
  bool _loading = true;

  /// Sobe a cada alteração salva (ficha, observação, dados) para as abas recarregarem.
  final _changes = ValueNotifier<int>(0);

  /// Ficha com edição não salva.
  final _anamnesisDirty = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _changes.dispose();
    _anamnesisDirty.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _patient == null;
      _error = null;
    });
    try {
      final results = await Future.wait([
        const PatientRepository().getById(widget.patientId),
        const AnamnesisRepository().getByPatient(widget.patientId),
      ]);
      if (!mounted) return;
      setState(() {
        _patient = results[0] as Patient;
        _status = (results[1] as Anamnesis).status;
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

  void _onChanged() {
    _changes.value++;
    _load();
  }

  Future<void> _launch(Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) showSnack(context, 'Não foi possível abrir.', error: true);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _anamnesisDirty,
      builder: (context, dirty, child) => PopScope(
        canPop: !dirty,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final leave = await confirmDialog(context,
              title: 'Sair sem salvar?',
              message: 'Há respostas da anamnese que ainda não foram salvas.',
              confirmLabel: 'Sair sem salvar');
          if (leave && context.mounted) {
            _anamnesisDirty.value = false;
            Navigator.pop(context);
          }
        },
        child: child!,
      ),
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.background,
          surfaceTintColor: Colors.transparent,
          title: const Text('Prontuário'),
        ),
        body: _body(),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _patient == null) return ErrorView(error: _error!, onRetry: _load);
    final p = _patient!;
    return DefaultTabController(
      length: RecordTabs.count,
      initialIndex: widget.initialTab.clamp(0, RecordTabs.count - 1),
      child: ContentWidth(
        child: Column(children: [
          _header(p),
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(icon: Icon(Icons.person_outline, size: 20), text: 'Dados pessoais'),
              Tab(icon: Icon(Icons.assignment_outlined, size: 20), text: 'Anamnese'),
              Tab(icon: Icon(Icons.photo_library_outlined, size: 20), text: 'Fotos'),
              Tab(icon: Icon(Icons.medical_services_outlined, size: 20), text: 'Atendimentos'),
              Tab(icon: Icon(Icons.spa_outlined, size: 20), text: 'Procedimentos'),
              Tab(icon: Icon(Icons.payments_outlined, size: 20), text: 'Financeiro'),
              Tab(icon: Icon(Icons.event_outlined, size: 20), text: 'Agendamentos'),
              Tab(icon: Icon(Icons.sticky_note_2_outlined, size: 20), text: 'Observações'),
              Tab(icon: Icon(Icons.timeline, size: 20), text: 'Linha do tempo'),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(children: [
              PersonalDataTab(patient: p, onChanged: _onChanged),
              AnamnesisTab(patient: p, dirty: _anamnesisDirty, onSaved: _onChanged),
              PhotosTab(patient: p, changes: _changes, onChanged: _onChanged),
              SessionsTab(patient: p, changes: _changes, onChanged: _onChanged),
              ProceduresDoneTab(patientId: p.id!, changes: _changes),
              PatientFinanceTab(patientId: p.id!, changes: _changes, onChanged: _onChanged),
              PatientAppointmentsTab(patient: p, changes: _changes, onChanged: _onChanged),
              NotesTab(patientId: p.id!, onChanged: _onChanged),
              TimelineTab(patientId: p.id!, changes: _changes),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _header(Patient p) {
    final info = <String>[
      if (p.age != null) '${p.age} anos',
      if (p.birthDate != null) 'Nasc. ${formatDate(p.birthDate)}',
      'Cadastrada em ${formatDate(p.createdAt)}',
    ];
    final whats = digitsOnly(p.whatsapp);
    final phone = digitsOnly(p.phone);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: SectionCard(
        child: Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              InitialsAvatar(p.fullName, radius: 26),
              const SizedBox(width: 14),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 140),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.fullName, style: heading(24)),
                  const SizedBox(height: 4),
                  Text(info.join(' · '), style: const TextStyle(color: AppColors.muted)),
                  if (_status != null) ...[
                    const SizedBox(height: 8),
                    AnamnesisStatusChip(_status!),
                  ],
                ]),
              ),
            ]),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (whats.length >= 10)
                OutlinedButton.icon(
                  onPressed: () => _launch(Uri.parse('https://wa.me/55$whats')),
                  icon: const Icon(Icons.chat_outlined, size: 18),
                  label: const Text('WhatsApp'),
                ),
              if (phone.length >= 10)
                OutlinedButton.icon(
                  onPressed: () => _launch(Uri(scheme: 'tel', path: phone)),
                  icon: const Icon(Icons.call_outlined, size: 18),
                  label: const Text('Ligar'),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}
