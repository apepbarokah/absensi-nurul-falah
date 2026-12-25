import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../core/widgets/app_widgets.dart';
import '../core/widgets/tiles.dart';
import 'holiday_screen.dart';
import 'late_attendance_screen.dart';
import 'school_api.dart';

/// Ringkasan pelajaran hari ini untuk beranda admin dan kepala sekolah.
String? lessonSummary(Object? data) {
  if (data is! Map) return null;
  int n(String key) => (data[key] as num?)?.toInt() ?? 0;
  if (n('jumlah') == 0) return 'Tidak ada pelajaran hari ini';
  if (n('kosong') + n('belum_dibuka') == 0) {
    return '${n('jumlah')} pelajaran hari ini, tidak ada yang terlewat';
  }
  return [
    '${n('jumlah')} pelajaran hari ini',
    if (n('kosong') > 0) '${n('kosong')} tanpa absensi',
    if (n('belum_dibuka') > 0) '${n('belum_dibuka')} belum dibuka',
  ].join(' \u00b7 ');
}

/// Pelajaran per tanggal dan status sesinya, agar absensi yang terlewat
/// cepat diketahui.
class MonitorScreen extends StatefulWidget {
  const MonitorScreen({super.key, required this.api, this.admin = false});
  final SchoolApi api;

  /// Admin dapat mengisi absensi yang terlewat, kepala sekolah hanya melihat.
  final bool admin;
  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> {
  static const _statuses = {
    'kosong': ('Tanpa absensi', Icons.error_outlined, Color(0xFFD32F2F)),
    'belum_dibuka': (
      'Belum dibuka',
      Icons.hourglass_empty_outlined,
      Color(0xFFF9A825),
    ),
    'berjalan': ('Berlangsung', Icons.play_circle_outlined, Brand.blue),
    'selesai': ('Selesai', Icons.check_circle_outlined, Color(0xFF2E7D32)),
    'nanti': ('Belum mulai', Icons.schedule_outlined, Brand.muted),
  };
  DateTime _date = toWib();
  String _filter = '';
  late Future<RowData> _future = _load();

  Future<RowData> _load() =>
      widget.api.call('pantauSesi', {'tanggal': dateKey(_date)});

  void _refresh() => setState(() {
    _future = _load();
  });

  Future<void> _pick() async {
    final now = toWib();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year, now.month, now.day - 31),
      lastDate: today,
    );
    if (picked == null || !mounted) return;
    _date = picked;
    _refresh();
  }

  String _detail(RowData row) {
    final status = valueOf(row, 'status');
    return [
      lessonTime(row),
      valueOf(row, 'guru'),
      if (status == 'selesai' || status == 'berjalan')
        '${row['hadir']} dari ${row['jumlah']} hadir',
    ].join(' \u00b7 ');
  }

  Widget _lesson(RowData row) {
    final (label, icon, color) =
        _statuses[row['status']] ?? ('', Icons.schedule_outlined, Brand.muted);
    final fill = row['status'] == 'kosong' && widget.admin;
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(
        '${valueOf(row, 'kelas')} \u00b7 ${valueOf(row, 'mapel')}',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        '${_detail(row)}\n$label${fill ? ' \u00b7 Ketuk untuk mengisi susulan' : ''}',
        style: const TextStyle(fontSize: 12),
      ),
      trailing: fill ? const Icon(Icons.chevron_right_outlined) : null,
      onTap: !fill
          ? null
          : () async {
              if (await openLateAttendance(context, widget.api, row) &&
                  mounted) {
                _refresh();
              }
            },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Pantau pelajaran'),
      actions: [
        IconButton(
          tooltip: 'Muat ulang',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh_outlined),
        ),
      ],
    ),
    body: FeatureData(
      keepPrevious: true,
      future: _future,
      onRetry: _refresh,
      builder: (data) {
        final all = rows(data);
        final shown = all
            .where((row) => _filter.isEmpty || row['status'] == _filter)
            .toList();
        final today = dateKey(_date) == dateKey(toWib());
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                OutlinedButton.icon(
                  onPressed: _pick,
                  icon: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: Text(
                    today ? 'Hari ini, ${longDate(_date)}' : longDate(_date),
                  ),
                ),
                const SizedBox(height: 12),
                if (data['libur'] case final String holiday) ...[
                  HolidayNotice(
                    holiday,
                    label: today ? 'Hari ini libur' : 'Tanggal ini libur',
                  ),
                  const SizedBox(height: 12),
                ],
                CountTiles(
                  [
                    for (final (key, label, color) in [
                      ('', 'Semua', Brand.ink),
                      for (final entry in _statuses.entries)
                        (entry.key, entry.value.$1, entry.value.$3),
                    ])
                      (
                        key: key,
                        label: label,
                        value: all
                            .where((row) => key.isEmpty || row['status'] == key)
                            .length,
                        color: color,
                      ),
                  ],
                  selected: _filter,
                  onSelected: (key) => setState(() => _filter = key),
                ),
                const SizedBox(height: 12),
                if (!today)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Tanggal lalu dibandingkan dengan jadwal yang berlaku sekarang.',
                    ),
                  ),
                if (shown.isEmpty)
                  const EmptyState(
                    icon: Icons.event_note_outlined,
                    title: 'Tidak ada pelajaran untuk pilihan ini.',
                  )
                else
                  GroupCard([
                    for (final row in shown) _lesson(row),
                  ], indent: 56),
              ],
            ),
          ),
        );
      },
    ),
  );
}
