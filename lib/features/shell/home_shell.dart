import 'package:flutter/material.dart';

import '../../core/env.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import '../agenda/agenda_page.dart';
import '../calculator/calculator_page.dart';
import '../dashboard/dashboard_page.dart';
import '../finance/finance_page.dart';
import '../patients/patients_page.dart';
import 'shell_tabs.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.profile});
  final StaffProfile profile;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  int _dashboardTick = 0;
  late String _displayName = widget.profile.displayName;
  final _patientsKey = GlobalKey<PatientsPageState>();
  final _agendaKey = GlobalKey<AgendaPageState>();
  final _financeKey = GlobalKey<FinancePageState>();

  void _select(int i) {
    setState(() {
      if (i == ShellTabs.home && _index != ShellTabs.home) _dashboardTick++;
      _index = i;
    });
    if (i == ShellTabs.agenda) _agendaKey.currentState?.reload();
    if (i == ShellTabs.finance) _financeKey.currentState?.reload();
  }

  void _openPatientSearch() {
    _select(ShellTabs.patients);
    WidgetsBinding.instance.addPostFrameCallback((_) => _patientsKey.currentState?.focusSearch());
  }

  Future<void> _editName() async {
    final ctrl = TextEditingController(text: _displayName);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Seu nome no sistema'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
              labelText: 'Nome', helperText: 'Aparece no histórico de alterações'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Salvar')),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await const AuthRepository().updateDisplayName(name);
      setState(() => _displayName = name);
      if (mounted) showSnack(context, 'Nome atualizado.');
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _changePassword() async {
    final a = TextEditingController();
    final b = TextEditingController();
    String? erro;
    final nova = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Trocar senha'),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: a, obscureText: true, decoration: const InputDecoration(labelText: 'Nova senha')),
              const SizedBox(height: 12),
              TextField(controller: b, obscureText: true, decoration: const InputDecoration(labelText: 'Repita a nova senha')),
              if (erro != null) ...[
                const SizedBox(height: 10),
                Text(erro!, style: TextStyle(color: Colors.red.shade700)),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                if (a.text.length < 8) {
                  set(() => erro = 'Use pelo menos 8 caracteres.');
                  return;
                }
                if (a.text != b.text) {
                  set(() => erro = 'As senhas não conferem.');
                  return;
                }
                Navigator.pop(c, a.text);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    a.dispose();
    b.dispose();
    if (nova == null || !mounted) return;
    try {
      await const AuthRepository().changePassword(nova);
      if (mounted) showSnack(context, 'Senha alterada. Use a nova senha no próximo login.');
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _signOut() async {
    final ok = await confirmDialog(context,
        title: 'Sair', message: 'Deseja sair do sistema?', confirmLabel: 'Sair');
    if (ok) await const AuthRepository().signOut();
  }

  Widget _userMenu({bool compact = false}) {
    return PopupMenuButton<String>(
      tooltip: 'Conta',
      onSelected: (v) => switch (v) {
        'name' => _editName(),
        'password' => _changePassword(),
        _ => _signOut(),
      },
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'name', child: ListTile(leading: Icon(Icons.badge_outlined), title: Text('Alterar meu nome'))),
        PopupMenuItem(value: 'password', child: ListTile(leading: Icon(Icons.key_outlined), title: Text('Trocar senha'))),
        PopupMenuItem(value: 'logout', child: ListTile(leading: Icon(Icons.logout), title: Text('Sair'))),
      ],
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: compact
            ? InitialsAvatar(_displayName, radius: 16)
            : Row(mainAxisSize: MainAxisSize.min, children: [
                InitialsAvatar(_displayName, radius: 16),
                const SizedBox(width: 8),
                Flexible(child: Text(_displayName, overflow: TextOverflow.ellipsis)),
              ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardPage(
        key: ValueKey(_dashboardTick),
        staffName: _displayName,
        onOpenSearch: _openPatientSearch,
        onOpenTab: _select,
        onDataChanged: () => setState(() => _dashboardTick++),
      ),
      AgendaPage(key: _agendaKey),
      PatientsPage(key: _patientsKey),
      FinancePage(key: _financeKey),
      const CalculatorPage(),
    ];
    const destinations = [
      (Icons.space_dashboard_outlined, Icons.space_dashboard, 'Início'),
      (Icons.calendar_month_outlined, Icons.calendar_month, 'Agenda'),
      (Icons.people_outline, Icons.people, 'Pacientes'),
      (Icons.payments_outlined, Icons.payments, 'Financeiro'),
      (Icons.calculate_outlined, Icons.calculate, 'Calculadora'),
    ];

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 900;
      final body = IndexedStack(index: _index, children: pages);
      if (wide) {
        final extended = c.maxWidth >= 1200;
        return Scaffold(
          body: Row(children: [
            NavigationRail(
              extended: extended,
              backgroundColor: AppColors.surface,
              selectedIndex: _index,
              onDestinationSelected: _select,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: extended
                    ? SizedBox(
                        width: 200,
                        child: Text(Env.clinicName, style: heading(19), textAlign: TextAlign.center))
                    : const Icon(Icons.spa_outlined, color: AppColors.primary),
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: SizedBox(width: extended ? 220 : 64, child: _userMenu(compact: !extended)),
                  ),
                ),
              ),
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ]),
        );
      }
      return Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.background,
          surfaceTintColor: Colors.transparent,
          title: Text(Env.clinicName, style: heading(20)),
          actions: [_userMenu(compact: true), const SizedBox(width: 4)],
        ),
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: [
            for (final d in destinations)
              NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
          ],
        ),
      );
    });
  }
}
