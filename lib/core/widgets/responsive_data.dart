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
        Card(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: box.maxWidth),
                child: DataTable(
                  columns: columns,
                  rows: rows,
                  sortColumnIndex: sortColumnIndex,
                  sortAscending: sortAscending,
                ),
              ),
            ),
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
