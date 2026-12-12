import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/restricted_access.dart';
import '../../core/ui.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import '../shell/home_shell.dart';
import 'login_page.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) {
        final session = auth.currentSession;
        if (session == null) {
          RestrictedAccess.lock();
          return const LoginPage();
        }
        return _StaffLoader(key: ValueKey(session.user.id));
      },
    );
  }
}

class _StaffLoader extends StatefulWidget {
  const _StaffLoader({super.key});

  @override
  State<_StaffLoader> createState() => _StaffLoaderState();
}

class _StaffLoaderState extends State<_StaffLoader> {
  late Future<StaffProfile?> _future = const AuthRepository().currentProfile();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<StaffProfile?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError) {
          return Scaffold(
            body: ErrorView(
              error: snap.error!,
              onRetry: () => setState(() => _future = const AuthRepository().currentProfile()),
            ),
          );
        }
        final profile = snap.data;
        if (profile == null || !profile.active) {
          return Scaffold(
            body: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.lock_outline, size: 40),
                const SizedBox(height: 12),
                const Text('Este usuário não tem acesso ao sistema.'),
                const SizedBox(height: 16),
                OutlinedButton(onPressed: () => const AuthRepository().signOut(), child: const Text('Sair')),
              ]),
            ),
          );
        }
        return HomeShell(profile: profile);
      },
    );
  }
}
