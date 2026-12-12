import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';

class TimelineTab extends StatefulWidget {
  const TimelineTab({super.key, required this.patientId, required this.changes});
  final String patientId;
  final ValueNotifier<int> changes;

  @override
  State<TimelineTab> createState() => _TimelineTabState();
}

class _TimelineTabState extends State<TimelineTab> {
  late Future<List<PatientEvent>> _future = _fetch();

  Future<List<PatientEvent>> _fetch() => const EventsRepository().list(widget.patientId);

  void _reload() {
    if (mounted) setState(() => _future = _fetch());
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

  IconData _icon(String kind) => switch (kind) {
        'cadastro' => Icons.person_add_alt,
        'anamnese' => Icons.assignment_outlined,
        'observacao' => Icons.sticky_note_2_outlined,
        'agenda' => Icons.event_outlined,
        'atendimento' => Icons.medical_services_outlined,
        'pagamento' => Icons.payments_outlined,
        'foto' => Icons.photo_camera_outlined,
        _ => Icons.circle_outlined,
      };

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        _reload();
        await _future;
      },
      child: FutureBuilder<List<PatientEvent>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
          final events = snap.data!;
          if (events.isEmpty) {
            return ListView(children: const [EmptyState(icon: Icons.timeline, message: 'Sem eventos.')]);
          }
          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: events.length,
            itemBuilder: (context, i) {
              final e = events[i];
              final last = i == events.length - 1;
              return IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(
                    width: 36,
                    child: Column(children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
                        child: Icon(_icon(e.kind), size: 16, color: AppColors.primary),
                      ),
                      if (!last) Expanded(child: Container(width: 1.5, color: AppColors.line)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 20, top: 3),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (e.description != null && e.description!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(e.description!),
                          ),
                        const SizedBox(height: 3),
                        Text(
                          '${formatDateTime(e.occurredAt)}${e.actorName != null ? ' · ${e.actorName}' : ''}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                        ),
                      ]),
                    ),
                  ),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}
