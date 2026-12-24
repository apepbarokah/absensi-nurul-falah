import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'motion.dart';

enum AttendanceStatus {
  hadir('Hadir', Color(0xFF2E7D32), Icons.check_circle_rounded),
  terlambat('Terlambat', Color(0xFFF9A825), Icons.schedule_rounded),
  izin('Izin', Color(0xFF4FC3F7), Icons.assignment_late_rounded),
  sakit('Sakit', Color(0xFF7E57C2), Icons.healing_rounded),
  alpa('Alpa', Color(0xFFD32F2F), Icons.cancel_rounded);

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
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconBadge(icon, color: ink),
                  const SizedBox(width: 10),
                  Flexible(
                    child: CountUp(value, style: theme.textTheme.headlineSmall),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Brand.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ikon dalam kotak berwarna muda, sama ukurannya di seluruh aplikasi.
class IconBadge extends StatelessWidget {
  const IconBadge(
    this.icon, {
    super.key,
    this.color = Brand.blue,
    this.size = 40,
  });
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(size * .32),
    ),
    child: Icon(icon, size: size * .55, color: color),
  );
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
    this.leading,
  });
  final Widget? leading;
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
          leading ?? FadeSlideIn(child: IconBadge(icon, size: 72)),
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
    icon: Icons.error_outline_rounded,
    title: message,
    action: FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
  );
}

class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key});
  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  static Widget _bar(double width) => Container(
    width: width,
    height: 12,
    decoration: BoxDecoration(
      color: Brand.line,
      borderRadius: BorderRadius.circular(6),
    ),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Sedang memuat',
    child: FadeTransition(
      opacity: Tween(begin: 1.0, end: .45).animate(_pulse),
      child: ListView.builder(
        padding: const EdgeInsets.all(24),
        itemCount: 4,
        itemBuilder: (context, index) => Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const IconBadge(Icons.circle_rounded, color: Brand.line),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [_bar(160), const SizedBox(height: 8), _bar(100)],
                ),
              ],
            ),
          ),
        ),
      ),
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
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, shown, _) => LinearProgressIndicator(
              value: shown,
              minHeight: 10,
              backgroundColor: Brand.page,
              semanticsLabel: 'Persentase kehadiran',
              borderRadius: BorderRadius.circular(5),
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 40,
          child: Text(
            '${(value * 100).round()}%',
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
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
