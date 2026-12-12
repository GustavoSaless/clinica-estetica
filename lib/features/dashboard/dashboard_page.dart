import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/formatters.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/agenda_finance_models.dart';
import '../../data/agenda_finance_repositories.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import '../agenda/agenda_page.dart';
import '../agenda/appointment_sheet.dart';
import '../patients/navigation.dart';
import '../sessions/session_detail_page.dart';
import '../sessions/session_form_page.dart';
import '../shell/shell_tabs.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.staffName,
    required this.onOpenSearch,
    required this.onOpenTab,
    required this.onDataChanged,
  });

  final String staffName;
  final VoidCallback onOpenSearch;
  final ValueChanged<int> onOpenTab;
  final VoidCallback onDataChanged;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardData {
  const _DashboardData(this.stats, this.recent, this.drafts, this.upcoming, this.sessions);
  final DashboardStats stats;
  final List<Patient> recent;
  final List<DraftAnamnesisItem> drafts;
  final List<Appointment> upcoming;
  final List<Session> sessions;
}

class _DashboardPageState extends State<DashboardPage> {
  late Future<_DashboardData> _future = _load();

  Future<_DashboardData> _load() async {
    const patients = PatientRepository();
    final r = await Future.wait([
      patients.stats(),
      patients.recent(limit: 5),
      const AnamnesisRepository().drafts(),
      const AppointmentsRepository().upcoming(limit: 6),
      const SessionsRepository().recent(limit: 5),
    ]);
    return _DashboardData(r[0] as DashboardStats, r[1] as List<Patient>, r[2] as List<DraftAnamnesisItem>,
        r[3] as List<Appointment>, r[4] as List<Session>);
  }

  Future<void> _refresh() async {
    final f = _load();
    setState(() => _future = f);
    await f;
  }

  Future<void> _go(Future<void> Function() action) async {
    await action();
    widget.onDataChanged();
  }

  String get _greeting {
    final h = DateTime.now().hour;
    final first = widget.staffName.split(' ').first;
    final g = h < 12 ? 'Bom dia' : (h < 18 ? 'Boa tarde' : 'Boa noite');
    return '$g, $first';
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: FutureBuilder<_DashboardData>(
        future: _future,
        builder: (context, snap) {
          return ListView(padding: const EdgeInsets.all(20), children: [
            ContentWidth(
              maxWidth: 1240,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(_greeting, style: heading(28)),
                const SizedBox(height: 4),
                Text(fmtDayLong(DateTime.now()), style: const TextStyle(color: AppColors.muted)),
                const SizedBox(height: 20),
                _shortcuts(context),
                const SizedBox(height: 22),
                if (snap.connectionState != ConnectionState.done)
                  const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
                else if (snap.hasError)
                  ErrorView(error: snap.error!, onRetry: _refresh)
                else
                  ..._content(snap.data!),
              ]),
            ),
          ]);
        },
      ),
    );
  }

  Widget _shortcuts(BuildContext context) {
    final List<(IconData, String, VoidCallback)> items = [
      (Icons.person_add_alt, 'Cadastrar paciente', () => _go(() => openNewPatient(context))),
      (Icons.search, 'Pesquisar paciente', widget.onOpenSearch),
      (Icons.calendar_month_outlined, 'Abrir agenda', () => widget.onOpenTab(ShellTabs.agenda)),
      (Icons.assignment_outlined, 'Nova anamnese', () => _go(() => openAnamnesisShortcut(context))),
      (
        Icons.medical_services_outlined,
        'Registrar atendimento',
        () => _go(() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SessionFormPage())))
      ),
      (Icons.payments_outlined, 'Abrir financeiro', () => widget.onOpenTab(ShellTabs.finance)),
      (Icons.calculate_outlined, 'Calculadora', () => widget.onOpenTab(ShellTabs.calculator)),
    ];
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final it in items)
        Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: it.$3,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(10)),
                  child: Icon(it.$1, size: 19, color: AppColors.primary),
                ),
                const SizedBox(width: 10),
                Text(it.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
    ]);
  }

  List<Widget> _content(_DashboardData d) {
    final s = d.stats;
    return [
      ResponsiveGrid(minItemWidth: 200, children: [
        StatTile(label: 'Pacientes cadastradas', value: '${s.totalPatients}', icon: Icons.people_outline),
        StatTile(label: 'Atendimentos do dia', value: '${s.appointmentsToday}', icon: Icons.event_available_outlined),
        StatTile(label: 'Faturamento do dia', value: formatMoney(s.receivedTodayCents), icon: Icons.today_outlined, color: AppColors.success),
        StatTile(label: 'Faturamento do mês', value: formatMoney(s.receivedMonthCents), icon: Icons.calendar_month_outlined, color: AppColors.success),
        StatTile(label: 'Valores pendentes', value: formatMoney(s.pendingTotalCents), icon: Icons.hourglass_bottom, color: AppColors.warning),
        StatTile(label: 'Anamneses em rascunho', value: '${s.anamnesesDraft}', icon: Icons.edit_note, color: AppColors.warning),
      ]),
      const SizedBox(height: 18),
      LayoutBuilder(builder: (context, c) {
        final cards = [
          _upcomingCard(d.upcoming),
          _recentCard(d.recent),
          _sessionsCard(d.sessions),
          _draftsCard(d.drafts),
        ];
        if (c.maxWidth < 760) {
          return Column(children: [for (final w in cards) Padding(padding: const EdgeInsets.only(bottom: 16), child: w)]);
        }
        return Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 16),
            Expanded(child: cards[1]),
          ]),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: cards[2]),
            const SizedBox(width: 16),
            Expanded(child: cards[3]),
          ]),
        ]);
      }),
    ];
  }

  Widget _upcomingCard(List<Appointment> list) {
    return SectionCard(
      title: 'Próximos agendamentos',
      trailing: TextButton(onPressed: () => widget.onOpenTab(ShellTabs.agenda), child: const Text('Agenda')),
      child: list.isEmpty
          ? const EmptyState(icon: Icons.event_available, message: 'Nenhum agendamento futuro.')
          : Column(children: [
              for (final a in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppointmentTile(a, showDate: true, onTap: () async {
                    if (await showAppointmentSheet(context, a)) widget.onDataChanged();
                  }),
                ),
            ]),
    );
  }

  Widget _recentCard(List<Patient> recent) {
    return SectionCard(
      title: 'Últimas pacientes cadastradas',
      child: recent.isEmpty
          ? const EmptyState(icon: Icons.person_outline, message: 'Nenhuma paciente cadastrada ainda.')
          : Column(children: [
              for (final p in recent)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: InitialsAvatar(p.fullName),
                  title: Text(p.fullName, overflow: TextOverflow.ellipsis),
                  subtitle: Text('Cadastrada em ${formatDate(p.createdAt)}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _go(() => openPatientRecord(context, p.id!)),
                ),
            ]),
    );
  }

  Widget _sessionsCard(List<Session> list) {
    return SectionCard(
      title: 'Procedimentos realizados recentemente',
      child: list.isEmpty
          ? const EmptyState(icon: Icons.medical_services_outlined, message: 'Nenhum atendimento registrado.')
          : Column(children: [
              for (final s in list)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.spa_outlined, color: AppColors.primary),
                  title: Text(s.procedureName, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${s.patientName ?? ''} · ${formatDateTime(s.performedAt)}'),
                  trailing: Text(formatMoney(s.chargedCents), style: const TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () => _go(() => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => SessionDetailPage(sessionId: s.id!)))),
                ),
            ]),
    );
  }

  Widget _draftsCard(List<DraftAnamnesisItem> drafts) {
    return SectionCard(
      title: 'Anamneses pendentes',
      child: drafts.isEmpty
          ? const EmptyState(icon: Icons.task_alt, message: 'Todas as fichas estão finalizadas.')
          : Column(children: [
              for (final d in drafts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.edit_note, color: AppColors.warning),
                  title: Text(d.patientName, overflow: TextOverflow.ellipsis),
                  subtitle: Text('Última alteração: ${formatDateTime(d.updatedAt)}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _go(() => openPatientRecord(context, d.patientId, initialTab: RecordTabs.anamnesis)),
                ),
            ]),
    );
  }
}
