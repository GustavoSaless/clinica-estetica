import 'package:flutter/material.dart';

import '../data/repositories.dart';

/// Dados sensíveis (CPF completo, busca por CPF/telefone) exigem
/// reconfirmar a senha. O desbloqueio vale por alguns minutos.
class RestrictedAccess {
  static const _window = Duration(minutes: 10);
  static DateTime? _until;

  static bool get isUnlocked => _until != null && DateTime.now().isBefore(_until!);

  static void lock() => _until = null;

  static Future<bool> ensureUnlocked(BuildContext context) async {
    if (isUnlocked) return true;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _PasswordDialog(),
    );
    if (ok == true) {
      _until = DateTime.now().add(_window);
      return true;
    }
    return false;
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_ctrl.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await const AuthRepository().reauthenticate(_ctrl.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = 'Senha incorreta.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Acesso restrito'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Confirme sua senha para ver CPF e telefone completos.'),
        const SizedBox(height: 14),
        TextField(
          controller: _ctrl,
          obscureText: true,
          autofocus: true,
          enabled: !_busy,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(labelText: 'Senha', errorText: _error),
        ),
      ]),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Confirmar'),
        ),
      ],
    );
  }
}
