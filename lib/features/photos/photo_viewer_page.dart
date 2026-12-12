import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/ui.dart';
import '../../data/photos.dart';
import '../sessions/payment_dialog.dart';
import 'compare_page.dart';

/// Tela cheia com carrossel (arrastar para os lados) e zoom por pinça.
/// Retorna true se alguma foto foi editada ou arquivada.
class PhotoViewerPage extends StatefulWidget {
  const PhotoViewerPage({super.key, required this.photos, this.initial = 0, this.canShare = false});
  final List<PatientPhoto> photos;
  final int initial;
  final bool canShare;

  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  late final PageController _ctrl = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  bool _changed = false;
  late final List<PatientPhoto> _photos = [...widget.photos];

  PatientPhoto get _p => _photos[_index];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _go(int d) {
    final n = (_index + d).clamp(0, _photos.length - 1);
    _ctrl.animateToPage(n, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Future<void> _edit() async {
    final caption = TextEditingController(text: _p.caption);
    final notes = TextEditingController(text: _p.notes);
    final label = TextEditingController(text: _p.sessionLabel);
    final angle = TextEditingController(text: _p.angle);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Editar informações da foto'),
        content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: label, decoration: const InputDecoration(labelText: 'Sessão')),
            const SizedBox(height: 10),
            TextField(controller: angle, decoration: const InputDecoration(labelText: 'Ângulo')),
            const SizedBox(height: 10),
            TextField(controller: caption, decoration: const InputDecoration(labelText: 'Legenda')),
            const SizedBox(height: 10),
            TextField(controller: notes, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Observações')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) {
      try {
        await const PhotosRepository()
            .updateInfo(_p.id, caption: caption.text, notes: notes.text, sessionLabel: label.text, angle: angle.text);
        _changed = true;
        if (mounted) showSnack(context, 'Informações atualizadas. A versão anterior fica na auditoria.');
      } catch (e) {
        if (mounted) showSnack(context, friendlyError(e), error: true);
      }
    }
    for (final c in [caption, notes, label, angle]) {
      c.dispose();
    }
  }

  Future<void> _archive() async {
    final reason = await askVoidReason(context, title: 'Arquivar foto');
    if (reason == null) return;
    try {
      await const PhotosRepository().archive(_p.id, reason);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text('${_index + 1} de ${_photos.length}'),
          actions: [
            IconButton(
              tooltip: 'Comparar antes e depois',
              icon: const Icon(Icons.compare),
              onPressed: _photos.length < 2
                  ? null
                  : () {
                      final s = [..._photos]..sort((a, b) => a.takenAt.compareTo(b.takenAt));
                      final before = s.first;
                      final after = s.first.id == p.id ? s.last : p;
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => BeforeAfterFullscreen(before: before, after: after, canShare: widget.canShare),
                      ));
                    },
            ),
            IconButton(tooltip: 'Editar informações', icon: const Icon(Icons.edit_outlined), onPressed: _edit),
            IconButton(tooltip: 'Arquivar', icon: const Icon(Icons.archive_outlined), onPressed: _archive),
          ],
        ),
        body: Column(children: [
          Expanded(
            child: Stack(children: [
              PageView.builder(
                controller: _ctrl,
                itemCount: _photos.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) {
                  final ph = _photos[i];
                  return InteractiveViewer(
                    minScale: 1,
                    maxScale: 5,
                    child: Center(
                      child: ph.url == null
                          ? const Icon(Icons.broken_image_outlined, color: Colors.white38, size: 48)
                          : Image.network(ph.url!, fit: BoxFit.contain),
                    ),
                  );
                },
              ),
              if (_index > 0)
                Positioned(left: 8, top: 0, bottom: 0, child: Center(child: _navBtn(Icons.chevron_left, () => _go(-1)))),
              if (_index < _photos.length - 1)
                Positioned(right: 8, top: 0, bottom: 0, child: Center(child: _navBtn(Icons.chevron_right, () => _go(1)))),
            ]),
          ),
          Container(
            width: double.infinity,
            color: const Color(0xFF1B1B1B),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: SafeArea(
              top: false,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.title.isEmpty ? 'Foto de evolução' : p.title,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text([formatDateTime(p.takenAt), if ((p.angle ?? '').isNotEmpty) p.angle!, if (p.createdByName != null) 'por ${p.createdByName}'].join(' · '),
                    style: const TextStyle(color: Colors.white70, fontSize: 13)),
                if ((p.caption ?? '').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(p.caption!, style: const TextStyle(color: Colors.white)),
                ],
                if ((p.notes ?? '').isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(p.notes!, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _navBtn(IconData icon, VoidCallback onTap) => Material(
        color: Colors.black45,
        shape: const CircleBorder(),
        child: IconButton(onPressed: onTap, icon: Icon(icon, color: Colors.white)),
      );
}
