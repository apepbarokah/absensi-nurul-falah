import 'package:material_ui/material_ui.dart';

enum AttendanceStatus {
  hadir('Hadir', Color(0xFF2E7D32), Icons.check_circle),
  terlambat('Terlambat', Color(0xFFF9A825), Icons.schedule),
  izin('Izin', Color(0xFF4FC3F7), Icons.assignment_late),
  sakit('Sakit', Color(0xFF7E57C2), Icons.healing),
  alpa('Alpa', Color(0xFFD32F2F), Icons.cancel);

  const AttendanceStatus(this.label, this.color, this.icon);
  final String label;
  final Color color;
  final IconData icon;
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});
  final AttendanceStatus status;

  @override
  Widget build(BuildContext context) {
    final darkText =
        status == AttendanceStatus.terlambat || status == AttendanceStatus.izin;
    final foreground = darkText ? const Color(0xFF1F2933) : Colors.white;
    return Chip(
      avatar: Icon(status.icon, size: 18, color: foreground),
      label: Text(status.label, style: TextStyle(color: foreground)),
      backgroundColor: status.color,
      side: BorderSide.none,
    );
  }
}

class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.accent,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = accent ?? theme.colorScheme.primary;
    final textInk = ink.computeLuminance() <= .18
        ? ink
        : Color.alphaBlend(const Color(0x73000000), ink);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: ink.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(icon, color: ink, size: 20),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: accent == null ? null : textInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    this.action,
  });
  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(detail!, textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Icons.error_outline,
    title: message,
    action: FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
  );
}

class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Sedang memuat',
    child: ListView.separated(
      padding: const EdgeInsets.all(24),
      itemCount: 3,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) => const Card(child: SizedBox(height: 72)),
    ),
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

void showAppSnackbar(
  BuildContext context,
  String message, {
  bool error = false,
}) {
  final colors = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: error ? colors.error : null,
        content: Text(
          message,
          style: error ? TextStyle(color: colors.onError) : null,
        ),
      ),
    );
}

class PersentaseBar extends StatelessWidget {
  const PersentaseBar({super.key, required this.fraction});
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final value = fraction.clamp(0.0, 1.0).toDouble();
    return Row(
      children: [
        Expanded(
          child: LinearProgressIndicator(
            value: value,
            minHeight: 8,
            semanticsLabel: 'Persentase kehadiran',
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 12),
        Text('${(value * 100).round()}%'),
      ],
    );
  }
}

class AvatarInisial extends StatelessWidget {
  const AvatarInisial(this.name, {super.key, this.radius = 28});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);
    return CircleAvatar(
      radius: radius,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      child: Text(
        words.take(2).map((word) => word.characters.first.toUpperCase()).join(),
      ),
    );
  }
}
