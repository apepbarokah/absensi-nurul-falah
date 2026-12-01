import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

class AppDataTable extends StatelessWidget {
  const AppDataTable({
    super.key,
    required this.columns,
    required this.rows,
    required this.mobileCards,
    this.sortColumnIndex,
    this.sortAscending = true,
    this.onPrevious,
    this.onNext,
  });
  final List<DataColumn> columns;
  final List<DataRow> rows;
  final List<Widget> mobileCards;
  final int? sortColumnIndex;
  final bool sortAscending;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (MediaQuery.sizeOf(context).width >= 800)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: columns,
            rows: rows,
            sortColumnIndex: sortColumnIndex,
            sortAscending: sortAscending,
          ),
        )
      else
        ...mobileCards,
      if (onPrevious != null || onNext != null)
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            TextButton(onPressed: onPrevious, child: const Text('Sebelumnya')),
            TextButton(onPressed: onNext, child: const Text('Berikutnya')),
          ],
        ),
    ],
  );
}

class FilterBar extends StatelessWidget {
  const FilterBar({
    super.key,
    required this.filters,
    this.appliedFilters = const [],
  });
  final List<Widget> filters;
  final List<Widget> appliedFilters;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(spacing: 12, runSpacing: 12, children: filters),
      if (appliedFilters.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: appliedFilters),
      ],
    ],
  );
}

class QrDisplay extends StatelessWidget {
  const QrDisplay({super.key, required this.data, this.size = 240});
  final String data;
  final double size;

  @override
  Widget build(BuildContext context) => QrImageView(
    data: data,
    size: size,
    backgroundColor: Colors.white,
    padding: const EdgeInsets.all(16),
    semanticsLabel: 'Kode QR absensi',
  );
}
