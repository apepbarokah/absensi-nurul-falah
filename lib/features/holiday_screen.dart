import 'package:material_ui/material_ui.dart';

import '../core/widgets/app_widgets.dart';
import '../core/widgets/tiles.dart';
import 'school_api.dart';

String _date(String value) => value.split('-').reversed.join('/');

String holidayRange(String from, String until) =>
    from == until ? _date(from) : '${_date(from)} – ${_date(until)}';

/// Pemberitahuan libur untuk beranda dan layar gerbang.
class HolidayNotice extends StatelessWidget {
  const HolidayNotice(this.name, {super.key, this.label = 'Hari ini libur'});
  final String name;
  final String label;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.event_busy_outlined),
      title: Text('$label: $name'),
    ),
  );
}

/// Kalender hari libur, hanya untuk admin.
class HolidayScreen extends StatefulWidget {
  const HolidayScreen({super.key, required this.api});
  final SchoolApi api;
  @override
  State<HolidayScreen> createState() => _HolidayScreenState();
}

class _HolidayScreenState extends State<HolidayScreen> {
  late Future<RowData> _future = widget.api.call('hariLibur');
  bool _busy = false;

  void _refresh() => setState(() {
    _future = widget.api.call('hariLibur');
  });

  Future<void> _run(Future<String?> Function() action) async {
    setState(() => _busy = true);
    try {
      final message = await action();
      if (mounted && message != null) showAppSnackbar(context, message);
    } catch (error) {
      if (mounted) showAppSnackbar(context, apiError(error), error: true);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _refresh();
      }
    }
  }

  Future<void> _add() async {
    final data = await showDialog<RowData>(
      context: context,
      builder: (context) => const _HolidayDialog(),
    );
    if (data == null || !mounted) return;
    await _run(() async {
      final saved = await widget.api.call('simpanLibur', data);
      final absent = (saved['alpa'] as num?)?.toInt() ?? 0;
      if (absent == 0 || !mounted) return 'Hari libur disimpan.';
      final remove = await confirmAction(
        context,
        title: 'Hapus Alpa pada hari libur?',
        message:
            'Hari libur sudah disimpan, tetapi ada $absent catatan Alpa gerbang pada tanggal itu. Alpa yang dihapus tidak bisa dikembalikan.',
        action: 'Hapus $absent Alpa',
      );
      if (!remove) {
        return 'Hari libur disimpan. $absent Alpa gerbang tetap ada.';
      }
      final cleared = await widget.api.call('simpanLibur', {
        ...data,
        'hapus_alpa': true,
      });
      return 'Hari libur disimpan. ${cleared['dihapus']} Alpa gerbang dihapus.';
    });
  }

  Future<void> _delete(RowData row) async {
    final range = holidayRange(valueOf(row, 'dari'), valueOf(row, 'sampai'));
    final confirm = await confirmAction(
      context,
      title: 'Hapus hari libur?',
      message:
          '${valueOf(row, 'nama')}, $range. Gerbang dan sesi pelajaran kembali mengikuti jadwal biasa.',
      action: 'Hapus',
    );
    if (!confirm || !mounted) return;
    await _run(() async {
      await widget.api.call('hapusLibur', {
        'dari': row['dari'],
        'sampai': row['sampai'],
      });
      return 'Hari libur dihapus.';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Hari libur')),
    body: FeatureData(
      keepPrevious: true,
      future: _future,
      onRetry: _refresh,
      builder: (data) {
        final list = rows(data);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Pada hari libur, QR gerbang ditutup, guru tidak dapat membuka sesi, dan Alpa massal di gerbang dimatikan.',
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _add,
                  icon: const Icon(Icons.add_outlined, size: 18),
                  label: const Text('Tambah libur'),
                ),
                const SizedBox(height: 12),
                if (list.isEmpty)
                  const EmptyState(
                    icon: Icons.event_busy_outlined,
                    title: 'Belum ada hari libur.',
                  )
                else
                  GroupCard([
                    for (final row in list)
                      ListTile(
                        leading: const Icon(Icons.event_busy_outlined),
                        title: Text(
                          valueOf(row, 'nama'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          holidayRange(
                            valueOf(row, 'dari'),
                            valueOf(row, 'sampai'),
                          ),
                        ),
                        trailing: IconButton(
                          tooltip: 'Hapus ${valueOf(row, 'nama')}',
                          icon: const Icon(Icons.delete_outlined),
                          onPressed: _busy ? null : () => _delete(row),
                        ),
                      ),
                  ], indent: 56),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _HolidayDialog extends StatefulWidget {
  const _HolidayDialog();
  @override
  State<_HolidayDialog> createState() => _HolidayDialogState();
}

class _HolidayDialogState extends State<_HolidayDialog> {
  final _name = TextEditingController();
  late String _from = dateKey(toWib());
  late String _until = _from;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final now = toWib();
    final range = await showDateRangePicker(
      context: context,
      initialDateRange: DateTimeRange(
        start: DateTime.parse(_from),
        end: DateTime.parse(_until),
      ),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2, 12, 31),
      helpText: 'Ketuk tanggal yang sama dua kali untuk satu hari',
    );
    if (range == null || !mounted) return;
    setState(() {
      _from = dateKey(range.start);
      _until = dateKey(range.end);
    });
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Isi nama libur.');
      return;
    }
    Navigator.pop<RowData>(context, {
      'nama': name,
      'dari': _from,
      'sampai': _until,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tambah libur'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          maxLength: 80,
          decoration: InputDecoration(
            labelText: 'Nama libur',
            hintText: 'Libur semester',
            errorText: _error,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _pick,
          icon: const Icon(Icons.calendar_today_outlined, size: 16),
          label: Text(holidayRange(_from, _until)),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(onPressed: _save, child: const Text('Simpan')),
    ],
  );
}
