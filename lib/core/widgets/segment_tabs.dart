import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// Pilihan bagian halaman dengan penanda yang bergeser. Semua pilihan selalu
/// terlihat, jadi tidak perlu membuka panel.
class SegmentTabs extends StatelessWidget {
  const SegmentTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Container(
      height: 52,
      padding: const EdgeInsets.all(4),
      decoration: const ShapeDecoration(
        color: Colors.white,
        shape: StadiumBorder(side: BorderSide(color: Brand.line)),
      ),
      child: Stack(
        children: [
          // Tanpa penanda bila tidak ada yang cocok dengan pilihan di sini.
          if (selected >= 0)
            AnimatedAlign(
              alignment: Alignment(
                labels.length < 2 ? 0 : -1 + 2 * selected / (labels.length - 1),
                0,
              ),
              duration: still
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1 / labels.length,
                heightFactor: 1,
                child: const DecoratedBox(
                  decoration: ShapeDecoration(
                    color: Brand.ink,
                    shape: StadiumBorder(),
                  ),
                ),
              ),
            ),
          Row(
            children: [
              for (final (index, label) in labels.indexed)
                Expanded(
                  child: Semantics(
                    selected: index == selected,
                    button: true,
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => onChanged(index),
                      child: Center(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: index == selected
                                ? Colors.white
                                : Brand.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
