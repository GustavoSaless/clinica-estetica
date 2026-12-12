import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';

class AnamnesisHistoryPage extends StatefulWidget {
  const AnamnesisHistoryPage({super.key, required this.anamnesisId, required this.patientName});
  final String anamnesisId;
  final String patientName;

  @override
  State<AnamnesisHistoryPage> createState() => _AnamnesisHistoryPageState();
}

class _AnamnesisHistoryPageState extends State<AnamnesisHistoryPage> {
  late Future<List<AnamnesisVersion>> _future = _fetch();

  Future<List<AnamnesisVersion>> _fetch() => const AnamnesisRepository().versions(widget.anamnesisId);

  String _transition(AnamnesisVersion v) {
    if (v.previousStatus == AnamnesisStatus.rascunho && v.newStatus == AnamnesisStatus.finalizada) {
      return 'Ficha finalizada';
    }
    if (v.newStatus == AnamnesisStatus.rascunho) return 'Rascunho salvo';
    return 'Respostas alteradas';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Histórico de versões'),
      ),
      body: FutureBuilder<List<AnamnesisVersion>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return ErrorView(error: snap.error!, onRetry: () => setState(() => _future = _fetch()));
          }
          final versions = snap.data!;
          return ListView(padding: const EdgeInsets.all(20), children: [
            ContentWidth(
              maxWidth: 820,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(widget.patientName, style: heading(24)),
                const SizedBox(height: 4),
                const Text('Versões anteriores nunca são apagadas.',
                    style: TextStyle(color: AppColors.muted)),
                const SizedBox(height: 18),
                if (versions.isEmpty)
                  const EmptyState(icon: Icons.history, message: 'A ficha ainda não foi salva nenhuma vez.'),
                for (final v in versions) ...[
                  _versionCard(v),
                  const SizedBox(height: 12),
                ],
              ]),
            ),
          ]);
        },
      ),
    );
  }

  Widget _versionCard(AnamnesisVersion v) {
    final changes = v.changes;
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(8)),
            child: Text('Versão ${v.versionNumber}',
                style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 12.5)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(_transition(v), style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 8),
        Text('${formatDateTime(v.changedAt)} · por ${v.changedByName}',
            style: const TextStyle(color: AppColors.muted, fontSize: 13)),
        const SizedBox(height: 12),
        if (changes.isEmpty)
          const Text('Nenhuma resposta alterada nesta versão.', style: TextStyle(color: AppColors.muted))
        else
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            initiallyExpanded: changes.length <= 4,
            title: Text('${changes.length} resposta${changes.length == 1 ? '' : 's'} alterada${changes.length == 1 ? '' : 's'}'),
            children: [
              for (final c in changes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    _diffLine('Antes', c.before, AppColors.muted),
                    _diffLine('Depois', c.after, AppColors.ink),
                  ]),
                ),
            ],
          ),
      ]),
    );
  }

  Widget _diffLine(String label, String value, Color color) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 58,
              child: Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12.5))),
          Expanded(child: Text(value, style: TextStyle(color: color))),
        ]),
      );
}
