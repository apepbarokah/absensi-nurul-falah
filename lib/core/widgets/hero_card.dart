import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'motion.dart';

typedef HeroAction = ({String label, IconData? icon, VoidCallback onTap});

/// Satu kartu utama di beranda: keadaan terpenting dan dua tindakan tersering.
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.label,
    required this.title,
    required this.stats,
    required this.primary,
    required this.secondary,
    this.note = '',
    this.statsCaption,
    this.progress,
  });
  final String label;
  final String title;
  final String note;
  final String? statsCaption;
  final List<(String, String)> stats;
  final HeroAction primary;
  final HeroAction secondary;
  final double? progress;

  Widget _button(HeroAction action, {required bool main}) {
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (action.icon != null) ...[
          Icon(action.icon, size: 18),
          const SizedBox(width: 6),
        ],
        Flexible(child: Text(action.label, textAlign: TextAlign.center)),
      ],
    );
    return PressScale(
      child: main
          ? FilledButton(onPressed: action.onTap, child: child)
          : OutlinedButton(
              onPressed: action.onTap,
              style: OutlinedButton.styleFrom(
                backgroundColor: Brand.page,
                side: BorderSide.none,
              ),
              child: child,
            ),
    );
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    elevation: 6,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Brand.blueSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Brand.blueInk,
                    ),
                  ),
                ),
              ),
              if (note.isNotEmpty)
                Text(
                  note,
                  style: const TextStyle(fontSize: 12, color: Brand.muted),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontSize: 28,
              height: 1.15,
              fontWeight: FontWeight.w800,
              letterSpacing: -.8,
              color: Brand.ink,
            ),
          ),
          if (progress case final value?) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              minHeight: 6,
              borderRadius: BorderRadius.circular(6),
              backgroundColor: Brand.page,
              semanticsLabel: 'Persentase kehadiran',
            ),
          ],
          const SizedBox(height: 16),
          if (statsCaption case final caption?) ...[
            Text(
              caption,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Brand.muted),
            ),
            const SizedBox(height: 8),
          ],
          IntrinsicHeight(
            child: Row(
              children: [
                for (final (index, (name, value)) in stats.indexed) ...[
                  if (index > 0)
                    const VerticalDivider(width: 1, color: Brand.line),
                  Expanded(
                    child: MergeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          children: [
                            Text(
                              name,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Brand.muted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              value,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: _button(secondary, main: false)),
              const SizedBox(width: 12),
              Expanded(child: _button(primary, main: true)),
            ],
          ),
        ],
      ),
    ),
  );
}

typedef MenuEntry = ({
  IconData icon,
  String title,
  String detail,
  Color color,
  VoidCallback onTap,
});

/// Petak menu dua kolom. Satu petak ganjil memakai lebar penuh.
class MenuGrid extends StatelessWidget {
  const MenuGrid(this.entries, {super.key});
  final List<MenuEntry> entries;

  Widget _tile(MenuEntry entry) => PressScale(
    child: Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: entry.onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: entry.color.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(entry.icon, size: 22, color: entry.color),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                entry.title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                entry.detail,
                style: const TextStyle(fontSize: 12, color: Brand.muted),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < entries.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _tile(entries[i])),
                if (i + 1 < entries.length) ...[
                  const SizedBox(width: 12),
                  Expanded(child: _tile(entries[i + 1])),
                ],
              ],
            ),
          ),
        ),
    ],
  );
}
