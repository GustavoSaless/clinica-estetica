import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';
import '../../data/models.dart';
import '../../data/photos.dart';
import 'compare_page.dart';
import 'photo_viewer_page.dart';

/// Aba "Fotos de evolução" do prontuário.
class PhotosTab extends StatefulWidget {
  const PhotosTab({super.key, required this.patient, required this.changes, required this.onChanged});
  final Patient patient;
  final ValueNotifier<int> changes;
  final VoidCallback onChanged;

  @override
  State<PhotosTab> createState() => _PhotosTabState();
}

class _PhotosData {
  const _PhotosData(this.consents, this.photos, this.sessions);
  final Map<ConsentKind, PhotoConsent> consents;
  final List<PatientPhoto> photos;
  final List<Session> sessions;
}

class _PhotosTabState extends State<PhotosTab> {
  late Future<_PhotosData> _future = _load();
  String? _beforeId;
  String? _afterId;

  Future<_PhotosData> _load() async {
    const repo = PhotosRepository();
    final r = await Future.wait([
      repo.consents(widget.patient.id!),
      repo.list(widget.patient.id!),
      const SessionsRepository().byPatient(widget.patient.id!),
    ]);
    return _PhotosData(r[0] as Map<ConsentKind, PhotoConsent>, r[1] as List<PatientPhoto>, r[2] as List<Session>);
  }

  void _reload() {
    if (mounted) setState(() => _future = _load());
  }

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_reload);
  }

  @override
  void dispose() {
    widget.changes.removeListener(_reload);
    super.dispose();
  }

  Future<void> _consent(ConsentKind kind, PhotoConsent? current) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ConsentDialog(patient: widget.patient, kind: kind, current: current),
    );
    if (saved == true) widget.onChanged();
  }

  Future<void> _add(ImageSource source, _PhotosData d) async {
    final picker = ImagePicker();
    final XFile? file;
    try {
      file = await picker.pickImage(source: source, maxWidth: 2400, maxHeight: 2400, imageQuality: 88);
    } catch (e) {
      if (mounted) showSnack(context, 'Não foi possível abrir a ${source == ImageSource.camera ? 'câmera' : 'galeria'}.', error: true);
      return;
    }
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => _PhotoDetailsPage(patient: widget.patient, file: file!, bytes: bytes, sessions: d.sessions),
    ));
    if (saved == true) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        _reload();
        await _future;
      },
      child: FutureBuilder<_PhotosData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
          return _content(snap.data!);
        },
      ),
    );
  }

  (PatientPhoto, PatientPhoto)? _pair(List<PatientPhoto> photos) {
    if (photos.length < 2) return null;
    final s = [...photos]..sort((a, b) => a.takenAt.compareTo(b.takenAt));
    final b = s.where((p) => p.id == _beforeId).firstOrNull ?? s.first;
    final a = s.where((p) => p.id == _afterId).firstOrNull ?? s.last;
    return (b, a);
  }

  Widget _content(_PhotosData d) {
    final storage = d.consents[ConsentKind.armazenamento];
    final publish = d.consents[ConsentKind.divulgacao];
    final canStore = storage?.granted ?? false;
    final canShare = publish?.granted ?? false;
    final pair = _pair(d.photos);

    final groups = <String, List<PatientPhoto>>{};
    for (final p in d.photos) {
      groups.putIfAbsent(formatDate(p.takenAt), () => []).add(p);
    }

    return ListView(padding: const EdgeInsets.all(20), children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        FilledButton.icon(
          onPressed: canStore ? () => _add(ImageSource.camera, d) : null,
          icon: const Icon(Icons.photo_camera_outlined, size: 18),
          label: const Text('Tirar foto'),
        ),
        OutlinedButton.icon(
          onPressed: canStore ? () => _add(ImageSource.gallery, d) : null,
          icon: const Icon(Icons.photo_library_outlined, size: 18),
          label: const Text('Da galeria'),
        ),
        _consentPill(ConsentKind.armazenamento, storage, 'Guardar fotos'),
        _consentPill(ConsentKind.divulgacao, publish, 'Divulgar'),
      ]),
      if (!canStore)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Toque em "Guardar fotos" e registre a autorização da paciente para tirar ou enviar fotos.',
              style: TextStyle(color: AppColors.warning, fontSize: 13)),
        ),
      if (pair != null) ...[
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).height * 0.72),
                child: BeforeAfterSlider(key: ValueKey('${pair.$1.id}-${pair.$2.id}'), before: pair.$1, after: pair.$2),
              ),
            ),
            const SizedBox(height: 6),
            Row(children: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: () async {
                  final r = await pickBeforeAfter(context, d.photos, pair.$1, pair.$2);
                  if (r != null) {
                    setState(() {
                      _beforeId = r.$1.id;
                      _afterId = r.$2.id;
                    });
                  }
                },
                child: const Text('Trocar fotos'),
              ),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => BeforeAfterFullscreen(before: pair.$1, after: pair.$2, canShare: canShare),
                )),
                icon: const Icon(Icons.fullscreen),
                label: const Text('Tela cheia'),
              ),
            ]),
          ]),
        ),
      ],
      const SizedBox(height: 18),
      if (d.photos.isEmpty)
        const SectionCard(child: EmptyState(icon: Icons.photo_outlined, message: 'Nenhuma foto de evolução registrada.'))
      else
        for (final e in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final p in e.value) _thumb(p, d.photos, canShare),
          ]),
          const SizedBox(height: 10),
        ],
    ]);
  }

  Widget _consentPill(ConsentKind kind, PhotoConsent? c, String label) {
    final granted = c?.granted ?? false;
    final state = c == null ? 'não registrado' : (granted ? 'autorizado' : 'não autorizado');
    return Tooltip(
      message: c == null
          ? '${kind.label}: toque para registrar'
          : '${kind.label}: ${granted ? 'autorizado' : 'não autorizado'} por ${c.declaredBy} em ${formatDateTime(c.recordedAt)}',
      child: ActionChip(
        avatar: Icon(granted ? Icons.check : Icons.lock_outline, size: 16, color: granted ? AppColors.success : AppColors.muted),
        label: Text('$label: $state'),
        labelStyle: TextStyle(color: granted ? AppColors.success : AppColors.muted, fontWeight: FontWeight.w600, fontSize: 13),
        backgroundColor: granted ? AppColors.successSoft : null,
        side: BorderSide(color: granted ? Colors.transparent : AppColors.line),
        onPressed: () => _consent(kind, c),
      ),
    );
  }

  Widget _thumb(PatientPhoto p, List<PatientPhoto> all, bool canShare) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
          builder: (_) => PhotoViewerPage(photos: all, initial: all.indexOf(p), canShare: canShare),
        ));
        if (changed == true) widget.onChanged();
      },
      child: SizedBox(
        width: 140,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 140,
            height: 170,
            decoration: BoxDecoration(color: AppColors.neutralSoft, borderRadius: BorderRadius.circular(12)),
            clipBehavior: Clip.antiAlias,
            child: p.url == null ? const Icon(Icons.broken_image_outlined) : Image.network(p.url!, fit: BoxFit.cover),
          ),
          const SizedBox(height: 4),
          Text(p.title.isEmpty ? 'Sem procedimento' : p.title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Autorização
// ---------------------------------------------------------------------
class _ConsentDialog extends StatefulWidget {
  const _ConsentDialog({required this.patient, required this.kind, this.current});
  final Patient patient;
  final ConsentKind kind;
  final PhotoConsent? current;

  @override
  State<_ConsentDialog> createState() => _ConsentDialogState();
}

class _ConsentDialogState extends State<_ConsentDialog> {
  late bool _granted = !(widget.current?.granted ?? false);
  late final _by = TextEditingController(text: widget.patient.fullName);
  final _notes = TextEditingController();
  bool _saving = false;

  String get _text => widget.kind == ConsentKind.armazenamento
      ? 'Autorizo a clínica a fotografar as áreas tratadas e a guardar essas imagens no meu prontuário, '
          'com acesso restrito à equipe, para acompanhar a evolução do tratamento.'
      : 'Autorizo a clínica a divulgar as imagens do meu tratamento (redes sociais, site e materiais), '
          'sem identificação do meu nome. Posso revogar esta autorização a qualquer momento.';

  @override
  void dispose() {
    _by.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_by.text.trim().length < 3) return;
    setState(() => _saving = true);
    try {
      await const PhotosRepository().recordConsent(
          patientId: widget.patient.id!, kind: widget.kind, granted: _granted, declaredBy: _by.text, notes: _notes.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        showSnack(context, friendlyError(e), error: true);
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.kind.label),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(10)),
              child: Text(_text),
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: true, label: Text('Autoriza')),
                ButtonSegment(value: false, label: Text('Não autoriza')),
              ],
              selected: {_granted},
              onSelectionChanged: (s) => setState(() => _granted = s.first),
            ),
            const SizedBox(height: 12),
            TextField(controller: _by, decoration: const InputDecoration(labelText: 'Declarado por (paciente ou responsável) *')),
            const SizedBox(height: 10),
            TextField(controller: _notes, decoration: const InputDecoration(labelText: 'Observação (ex.: termo assinado em papel)')),
            const SizedBox(height: 10),
            Text(
              widget.kind == ConsentKind.armazenamento
                  ? 'Esta autorização é separada da autorização de divulgação. Cada alteração fica registrada.'
                  : 'Sem esta autorização, as fotos ficam apenas para uso interno. Cada alteração fica registrada.',
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Registrar')),
      ],
    );
  }
}

// ---------------------------------------------------------------------
// Detalhes antes de enviar a foto
// ---------------------------------------------------------------------
class _PhotoDetailsPage extends StatefulWidget {
  const _PhotoDetailsPage({required this.patient, required this.file, required this.bytes, required this.sessions});
  final Patient patient;
  final XFile file;
  final List<int> bytes;
  final List<Session> sessions;

  @override
  State<_PhotoDetailsPage> createState() => _PhotoDetailsPageState();
}

class _PhotoDetailsPageState extends State<_PhotoDetailsPage> {
  static const _angles = ['Frente', 'Perfil direito', 'Perfil esquerdo', '3/4 direito', '3/4 esquerdo', 'Detalhe'];
  static const _labels = ['Inicial', 'Sessão 1', 'Sessão 2', 'Sessão 3', 'Sessão 4', 'Sessão 5', 'Final', 'Retorno'];
  Session? _session;
  String? _label;
  String? _angle;
  DateTime _takenAt = DateTime.now();
  final _caption = TextEditingController();
  final _notes = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // sugere o atendimento de hoje, se houver
    final today = widget.sessions.where((s) => _sameDay(s.performedAt, DateTime.now()));
    if (today.isNotEmpty) _session = today.first;
    _label = widget.sessions.isEmpty ? 'Inicial' : null;
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  void dispose() {
    _caption.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final name = widget.file.name.toLowerCase();
    final ext = name.endsWith('.png') ? 'png' : (name.endsWith('.webp') ? 'webp' : 'jpg');
    try {
      await const PhotosRepository().upload(
        patientId: widget.patient.id!,
        photoId: newUuid(),
        bytes: Uint8List.fromList(widget.bytes),
        extension: ext,
        takenAt: _takenAt,
        sessionId: _session?.id,
        procedureName: _session?.procedureName,
        sessionLabel: _label,
        angle: _angle,
        caption: _caption.text,
        notes: _notes.text,
      );
      if (!mounted) return;
      showSnack(context, 'Foto salva no prontuário.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        showSnack(context, friendlyError(e), error: true);
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Nova foto de evolução'),
      ),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        ContentWidth(
          maxWidth: 720,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                color: Colors.black,
                height: 320,
                child: Image.memory(Uint8List.fromList(widget.bytes), fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 16),
            SectionCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DropdownButtonFormField<String>(
                  initialValue: _session?.id,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Atendimento / procedimento'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Sem vínculo')),
                    for (final s in widget.sessions)
                      DropdownMenuItem(value: s.id, child: Text('${s.procedureName} — ${formatDate(s.performedAt)}', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _session = widget.sessions.where((s) => s.id == v).firstOrNull),
                ),
                const SizedBox(height: 14),
                const Text('Sessão'),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final l in _labels)
                    ChoiceChip(label: Text(l), selected: _label == l, onSelected: (on) => setState(() => _label = on ? l : null)),
                ]),
                const SizedBox(height: 14),
                const Text('Ângulo'),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final a in _angles)
                    ChoiceChip(label: Text(a), selected: _angle == a, onSelected: (on) => setState(() => _angle = on ? a : null)),
                ]),
                const SizedBox(height: 14),
                InkWell(
                  onTap: () async {
                    final d = await showDatePicker(
                        context: context, initialDate: _takenAt, firstDate: DateTime(2000), lastDate: DateTime.now());
                    if (d != null) setState(() => _takenAt = DateTime(d.year, d.month, d.day, _takenAt.hour, _takenAt.minute));
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Data da foto', suffixIcon: Icon(Icons.calendar_today_outlined, size: 20)),
                    child: Text(formatDate(_takenAt)),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(controller: _caption, decoration: const InputDecoration(labelText: 'Legenda')),
                const SizedBox(height: 14),
                TextField(controller: _notes, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Observações')),
              ]),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.cloud_upload_outlined),
              label: const Text('Salvar no prontuário'),
            ),
          ]),
        ),
      ]),
    );
  }
}
