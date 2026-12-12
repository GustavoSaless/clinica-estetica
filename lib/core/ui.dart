import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/agenda_finance_models.dart';
import '../data/models.dart';
import 'theme.dart';

String friendlyError(Object e) {
  if (e is PostgrestException) {
    switch (e.code) {
      case '23505':
        return e.message.contains('cpf')
            ? 'Já existe uma paciente cadastrada com este CPF.'
            : 'Registro duplicado.';
      case '42501':
        return 'Você não tem permissão para esta ação.';
      case '23514':
        return 'Algum campo está em formato inválido.';
      case '22023':
      case 'P0001':
        return e.message;
      case 'PGRST116':
        return 'Registro não encontrado.';
      case '23P01':
        return 'Já existe um agendamento nesse horário. Escolha outro horário livre.';
    }
    return 'Erro no banco de dados: ${e.message}';
  }
  if (e is AuthException) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) return 'E-mail ou senha incorretos.';
    return e.message;
  }
  final s = e.toString();
  if (s.contains('SocketException') ||
      s.contains('ClientException') ||
      s.contains('Failed host lookup')) {
    return 'Sem conexão com a internet. Verifique a rede e tente novamente.';
  }
  return 'Algo deu errado. Tente novamente.';
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? Colors.red.shade700 : AppColors.ink,
    ));
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirmar',
  String cancelLabel = 'Cancelar',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(cancelLabel)),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(confirmLabel)),
      ],
    ),
  );
  return ok ?? false;
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.title, this.trailing});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final String? title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      padding: padding,
      child: title == null
          ? child
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(child: Text(title!, style: heading(18))),
                  if (trailing != null) trailing!,
                ]),
                const SizedBox(height: 12),
                child,
              ],
            ),
    );
  }
}

class AnamnesisStatusChip extends StatelessWidget {
  const AnamnesisStatusChip(this.status, {super.key});
  final AnamnesisStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (status) {
      AnamnesisStatus.rascunho => (AppColors.warningSoft, AppColors.warning, Icons.edit_note),
      AnamnesisStatus.finalizada => (AppColors.successSoft, AppColors.success, Icons.verified_outlined),
      AnamnesisStatus.atualizada => (AppColors.infoSoft, AppColors.info, Icons.history),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: fg),
        const SizedBox(width: 5),
        Text('Anamnese: ${status.label}',
            style: TextStyle(color: fg, fontSize: 12.5, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_outlined, size: 40, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(friendlyError(error), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          OutlinedButton.icon(
              onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Tentar novamente')),
        ]),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(children: [
        Icon(icon, size: 34, color: AppColors.muted),
        const SizedBox(height: 10),
        Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
      ]),
    );
  }
}

class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(this.name, {super.key, this.radius = 20});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty
        ? '?'
        : (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.primarySoft,
      child: Text(initials,
          style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600, fontSize: radius * 0.75)),
    );
  }
}

/// Largura máxima de conteúdo em telas grandes.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = 1100});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}

/// Cores dos indicadores da agenda.
(Color, Color) appointmentColors(AppointmentStatus s) => switch (s) {
      AppointmentStatus.agendado => (AppColors.primarySoft, AppColors.primary),
      AppointmentStatus.confirmado => (AppColors.infoSoft, AppColors.info),
      AppointmentStatus.emAtendimento => (AppColors.warningSoft, AppColors.warning),
      AppointmentStatus.concluido => (AppColors.successSoft, AppColors.success),
      AppointmentStatus.cancelado => (AppColors.neutralSoft, AppColors.muted),
      AppointmentStatus.naoCompareceu => (AppColors.dangerSoft, AppColors.danger),
    };

class AppointmentStatusChip extends StatelessWidget {
  const AppointmentStatusChip(this.status, {super.key});
  final AppointmentStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = appointmentColors(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(status.label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// Número grande com rótulo (cards de resumo).
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, required this.icon, this.color});
  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color ?? AppColors.primary, size: 22),
        const SizedBox(height: 12),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: heading(28, color: color ?? AppColors.ink))),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
      ]),
    );
  }
}

/// Grade responsiva de cards com a mesma largura.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({super.key, required this.children, this.minItemWidth = 200, this.gap = 12});
  final List<Widget> children;
  final double minItemWidth;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = (c.maxWidth / minItemWidth).floor().clamp(1, children.length.clamp(1, 6));
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final ch in children) SizedBox(width: w, child: ch),
      ]);
    });
  }
}
