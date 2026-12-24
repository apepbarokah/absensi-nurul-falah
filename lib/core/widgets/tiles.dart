import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'app_widgets.dart';
import 'motion.dart';

typedef TileAction = ({IconData icon, String label, VoidCallback? onTap});

/// Tombol sejajar sama lebar, ikon di atas tulisan.
class ActionTiles extends StatelessWidget {
  const ActionTiles(this.actions, {super.key});
  final List<TileAction> actions;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, action) in actions.indexed) ...[
          if (index > 0) const SizedBox(width: 8),
          Expanded(
            child: PressScale(
              child: Card(
                margin: EdgeInsets.zero,
                child: InkWell(
                  onTap: action.onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 12,
                    ),
                    child: Opacity(
                      opacity: action.onTap == null ? .45 : 1,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(action.icon, size: 24),
                          const SizedBox(height: 6),
                          Text(
                            action.label,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

typedef Count = ({String key, String label, int value, Color color});

/// Petak angka per status. Bila [onSelected] diisi, petaknya menjadi saringan.
class CountTiles extends StatelessWidget {
  const CountTiles(this.counts, {super.key, this.selected, this.onSelected});
  final List<Count> counts;
  final String? selected;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final columns = bounds.maxWidth >= 640
          ? counts.length
          : counts.length == 5
          ? 5
          : 3;
      const gap = 6.0;
      final width = (bounds.maxWidth - (columns - 1) * gap) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final count in counts)
            SizedBox(width: width, child: _tile(count)),
        ],
      );
    },
  );

  Widget _tile(Count count) {
    final active = count.key == selected;
    return Semantics(
      key: ValueKey('hitung-${count.key}'),
      button: onSelected != null,
      selected: onSelected == null ? null : active,
      child: Card(
        margin: EdgeInsets.zero,
        color: active ? Brand.ink : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: InkWell(
          onTap: onSelected == null ? null : () => onSelected!(count.key),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
            child: MergeSemantics(
              child: Column(
                children: [
                  CountUp(
                    '${count.value}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: active ? Colors.white : Brand.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    count.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: active ? Colors.white : Brand.muted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: 18,
                    height: 3,
                    decoration: BoxDecoration(
                      color: count.color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Baris-baris dalam satu kartu, dipisah garis tipis.
class GroupCard extends StatelessWidget {
  const GroupCard(this.children, {super.key, this.indent = 72});
  final List<Widget> children;
  final double indent;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    child: Column(
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) Divider(height: 1, indent: indent),
          child,
        ],
      ],
    ),
  );
}

/// Status kehadiran sebagai label berwarna muda.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, this.status});
  final AttendanceStatus? status;

  @override
  Widget build(BuildContext context) {
    final tone = status?.color ?? Brand.muted;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(tone.withValues(alpha: .13), Colors.white),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          status?.label ?? 'Belum',
          style: TextStyle(
            color: Color.alphaBlend(const Color(0x88000000), tone),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
