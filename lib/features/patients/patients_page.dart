import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/restricted_access.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import 'navigation.dart';

class PatientsPage extends StatefulWidget {
  const PatientsPage({super.key});

  @override
  State<PatientsPage> createState() => PatientsPageState();
}

class PatientsPageState extends State<PatientsPage> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  bool _byDocument = false;
  bool _loading = true;
  Object? _error;
  List<Patient> _results = const [];
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void focusSearch() => _focus.requestFocus();

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _run);
  }

  Future<void> _run() async {
    final id = ++_requestId;
    final q = _search.text;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      const repo = PatientRepository();
      final List<Patient> res;
      if (_byDocument) {
        res = digitsOnly(q).length < 4 ? const [] : await repo.searchByDocument(q);
      } else {
        res = await repo.searchByName(q);
      }
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _toggleMode() async {
    if (!_byDocument) {
      final ok = await RestrictedAccess.ensureUnlocked(context);
      if (!ok) return;
    }
    setState(() {
      _byDocument = !_byDocument;
      _search.clear();
    });
    _run();
    _focus.requestFocus();
  }

  Future<void> _open(Future<void> Function() action) async {
    await action();
    if (mounted) _run();
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(() => openNewPatient(context)),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Nova paciente'),
      ),
      body: ContentWidth(
        maxWidth: 900,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Pacientes', style: heading(28)),
              const SizedBox(height: 14),
              TextField(
                controller: _search,
                focusNode: _focus,
                onChanged: _onChanged,
                keyboardType: _byDocument ? TextInputType.number : TextInputType.name,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: _byDocument ? 'Digite CPF ou telefone (mín. 4 dígitos)' : 'Buscar pelo nome',
                  prefixIcon: Icon(_byDocument ? Icons.lock_open : Icons.search),
                  suffixIcon: q.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Limpar',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            _run();
                          },
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _toggleMode,
                  icon: Icon(_byDocument ? Icons.badge_outlined : Icons.lock_outline, size: 18),
                  label: Text(_byDocument ? 'Voltar à busca por nome' : 'Buscar por CPF ou telefone (restrito)'),
                ),
              ),
            ]),
          ),
          Expanded(child: _list(q)),
        ]),
      ),
    );
  }

  Widget _list(String q) {
    if (_loading && _results.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(error: _error!, onRetry: _run);
    if (_results.isEmpty) {
      final msg = _byDocument
          ? (digitsOnly(q).length < 4 ? 'Digite pelo menos 4 dígitos.' : 'Nenhuma paciente encontrada.')
          : (q.isEmpty ? 'Nenhuma paciente cadastrada ainda.' : 'Nenhuma paciente encontrada para "$q".');
      return ListView(children: [EmptyState(icon: Icons.person_search_outlined, message: msg)]);
    }
    return RefreshIndicator(
      onRefresh: _run,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
        itemCount: _results.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          if (i == 0) {
            return Text(
              q.isEmpty && !_byDocument
                  ? 'Cadastradas recentemente'
                  : '${_results.length} resultado${_results.length == 1 ? '' : 's'}',
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            );
          }
          final p = _results[i - 1];
          final details = <String>[
            if (p.age != null) '${p.age} anos',
            if (_byDocument && p.cpf != null) 'CPF ${formatCpf(p.cpf)}',
            if (_byDocument && p.phone != null) formatPhone(p.phone),
            'Cadastrada em ${formatDate(p.createdAt)}',
          ];
          return Material(
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
            child: ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              leading: InitialsAvatar(p.fullName),
              title: Text(p.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(details.join(' · ')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(() => openPatientRecord(context, p.id!)),
            ),
          );
        },
      ),
    );
  }
}
