import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/app_theme.dart';
import '../core/widgets/app_widgets.dart';
import '../core/widgets/segment_tabs.dart';
import '../core/widgets/tiles.dart';
import '../core/widgets/responsive_data.dart';
import 'holiday_screen.dart';
import 'report_export.dart';
import 'school_api.dart';

String _clock(Object? value) => clockWib(value).replaceAll(' WIB', '');
String _dotted(Object? time) => '$time'.replaceAll(':', '.');

/// Ringkasan gerbang hari ini untuk beranda admin dan kepala sekolah.
String? gateSummary(Object? data) {
  if (data is! Map) return null;
  int n(String key) => (data[key] as num?)?.toInt() ?? 0;
  if (data['hari_sekolah'] != true && n('belum') == n('siswa')) {
    final holiday = data['libur'];
    return holiday == null
        ? 'Hari ini bukan hari sekolah'
        : 'Hari ini libur: $holiday';
  }
  return [
    '${n('datang')} dari ${n('siswa')} siswa datang',
    if (n('terlambat') > 0) '${n('terlambat')} terlambat',
    if (n('izin') > 0) '${n('izin')} izin/sakit',
    if (n('alpa') > 0) '${n('alpa')} alpa',
    if (n('belum') > 0) '${n('belum')} belum tercatat',
  ].join(' \u00b7 ');
}

/// Rentang ekspor gerbang. Semester ganjil mulai Juli, genap mulai Januari.
(DateTime, DateTime) gatePeriod(String period, DateTime now) {
  final today = DateTime.utc(now.year, now.month, now.day);
  final semester = DateTime.utc(now.year, now.month <= 6 ? 1 : 7);
  return switch (period) {
    'Semester ini' => (semester, today),
    'Semester lalu' => (
      DateTime.utc(semester.year, semester.month - 6),
      semester.subtract(const Duration(days: 1)),
    ),
    _ => (DateTime.utc(now.year, now.month), today),
  };
}

/// Absensi gerbang harian. Kepala sekolah dan wali kelas hanya melihat rekapnya.
class GateScreen extends StatefulWidget {
  const GateScreen({super.key, required this.api, required this.admin});
  final SchoolApi api;
  final bool admin;
  @override
  State<GateScreen> createState() => _GateScreenState();
}

class _GateScreenState extends State<GateScreen> {
  DateTime _date = toWib();
  late Future<RowData> _future = _load();
  final _search = TextEditingController();
  Timer? _poll;
  String? _kind;
  String _filter = '';
  String _class = '';
  int _limit = 30;
  bool _busy = false;
  bool _polling = false;

  bool get _today => dateKey(_date) == dateKey(toWib());
  bool get _ahead => dateKey(_date).compareTo(dateKey(toWib())) > 0;

  Future<RowData> _load() =>
      widget.api.call('rekapGerbang', {'dari': dateKey(_date)});

  void _refresh() => setState(() {
    _future = _load();
  });

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _update());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Pembaruan berkala. Data terakhir tetap tampil jika jaringan terganggu.
  Future<void> _update() async {
    if (_polling || !_today) return;
    _polling = true;
    final current = _future;
    try {
      final result = await _load();
      if (mounted && identical(current, _future)) {
        setState(() {
          _future = SynchronousFuture(result);
        });
      }
    } catch (_) {
      // Dicoba lagi pada putaran berikutnya.
    } finally {
      _polling = false;
    }
  }

  Future<void> _pickDate() async {
    final now = toWib();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 4),
      // Admin dapat mencatat izin untuk hari yang belum tiba.
      lastDate: DateTime(
        now.year,
        now.month,
        now.day + (widget.admin ? 31 : 0),
      ),
    );
    if (picked == null || !mounted) return;
    _date = picked;
    _limit = 30;
    _refresh();
  }

  Future<void> _export() async {
    final now = toWib();
    final period = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Periode ekspor'),
        children: [
          for (final option in const [
            'Bulan ini',
            'Semester ini',
            'Semester lalu',
            'Pilih tanggal',
          ])
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              onPressed: () => Navigator.pop(context, option),
              child: Text(option),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(
              'Rincian per hari disertakan untuk rentang hingga 31 hari. Rentang yang lebih panjang berisi jumlah per siswa.',
            ),
          ),
        ],
      ),
    );
    if (period == null || !mounted) return;
    var (start, end) = gatePeriod(period, now);
    if (period == 'Pilih tanggal') {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(now.year - 4),
        lastDate: DateTime(now.year, now.month, now.day),
      );
      if (range == null || !mounted) return;
      (start, end) = (range.start, range.end);
    }
    setState(() => _busy = true);
    try {
      final from = dateKey(start);
      final until = dateKey(end);
      final totals =
          DateTime.parse(until).difference(DateTime.parse(from)).inDays > 31;
      final result = await widget.api.call('rekapGerbang', {
        'dari': from,
        'sampai': until,
        if (totals) 'ringkas': true,
        if (_class.isNotEmpty) 'kelas': _class,
      });
      final data = rows(result);
      if (!mounted) return;
      final empty = totals
          ? data.every(
              (row) => AttendanceStatus.values.every(
                (status) => ((row[status.name] as num?) ?? 0) == 0,
              ),
            )
          : data.isEmpty;
      if (empty) {
        showAppSnackbar(context, 'Belum ada catatan pada rentang ini.');
        return;
      }
      final bytes = createGateExcel(
        data,
        from: from,
        until: until,
        totals: totals,
      );
      final anchor = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: 'gerbang-$from.xlsx',
              mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          fileNameOverrides: ['gerbang-$from.xlsx'],
          sharePositionOrigin: anchor == null
              ? null
              : anchor.localToGlobal(Offset.zero) & anchor.size,
        ),
      );
    } catch (error) {
      if (mounted) {
        showAppSnackbar(
          context,
          error is SchoolError ? apiError(error) : 'Ekspor gagal. Coba lagi.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _settings(RowData settings) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _GateSettingsDialog(api: widget.api, settings: settings),
    );
    if (saved == true && mounted) {
      showAppSnackbar(context, 'Jam gerbang disimpan.');
      _refresh();
    }
  }

  Future<void> _holidays() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (context) => HolidayScreen(api: widget.api)),
    );
    if (mounted) _refresh();
  }

  Future<void> _edit(RowData row) async {
    final message = await showDialog<String>(
      context: context,
      builder: (context) =>
          _GateDialog(api: widget.api, row: row, date: dateKey(_date)),
    );
    if (message == null || !mounted) return;
    showAppSnackbar(context, message);
    _refresh();
  }

  Future<void> _markAbsent(int missing) async {
    final confirm = await confirmAction(
      context,
      title: 'Tandai sisanya Alpa?',
      message:
          '$missing siswa tanpa catatan pada ${_shortDate(_date)} akan dicatat Alpa. Anda tetap dapat mengubahnya satu per satu.',
      action: 'Tandai Alpa',
    );
    if (!confirm || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await widget.api.call('tandaiAlpaGerbang', {
        'tanggal': dateKey(_date),
      });
      if (!mounted) return;
      showAppSnackbar(context, '${result['alpa']} siswa dicatat Alpa.');
      _refresh();
    } catch (error) {
      if (mounted) showAppSnackbar(context, apiError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _shortDate(DateTime date) =>
      dateKey(date).split('-').reversed.join('/');

  static bool _matches(RowData row, String filter) => switch (filter) {
    '' => true,
    'belum' => row['status_absensi'] == null,
    'belum_pulang' => row['jam_datang'] != null && row['jam_pulang'] == null,
    'pulang' => row['jam_pulang'] != null,
    _ => row['status_absensi'] == filter,
  };

  @override
  Widget build(BuildContext context) => FeatureData(
    keepPrevious: true,
    future: _future,
    onRetry: _refresh,
    builder: (data) {
      final settings = Map<String, dynamic>.from(data['pengaturan'] as Map);
      final holiday = data['libur'];
      final now = toWib().toIso8601String().substring(11, 16);
      final arrivalClosed =
          !_today || now.compareTo(valueOf(settings, 'datang_tutup')) >= 0;
      final kind = _kind ?? (arrivalClosed ? 'pulang' : 'datang');
      final all = rows(data);
      final classes = <String, String>{
        for (final row in all) valueOf(row, 'id_kelas'): valueOf(row, 'kelas'),
      };
      final inClass = all
          .where((row) => _class.isEmpty || row['id_kelas'] == _class)
          .toList();
      final query = _search.text.trim().toLowerCase();
      final shown = inClass
          .where(
            (row) =>
                _matches(row, _filter) &&
                (query.isEmpty ||
                    valueOf(row, 'siswa').toLowerCase().contains(query) ||
                    valueOf(row, 'nisn').contains(query)),
          )
          .toList();
      final missing = all.where((row) => _matches(row, 'belum')).length;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickDate,
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text(
              _today ? 'Hari ini, ${longDate(_date)}' : longDate(_date),
            ),
          ),
          const SizedBox(height: 8),
          ActionTiles([
            (
              icon: Icons.table_chart_outlined,
              label: 'Ekspor Excel',
              onTap: _busy ? null : _export,
            ),
            if (widget.admin) ...[
              (
                icon: Icons.schedule_outlined,
                label: 'Atur jam',
                onTap: _busy ? null : () => _settings(settings),
              ),
              (
                icon: Icons.event_busy_outlined,
                label: 'Hari libur',
                onTap: _busy ? null : _holidays,
              ),
            ],
          ]),
          const SizedBox(height: 14),
          if (holiday != null) ...[
            HolidayNotice(
              '$holiday',
              label: _today ? 'Hari ini libur' : 'Tanggal ini libur',
            ),
            const SizedBox(height: 16),
          ],
          if (_ahead) ...[
            const Text(
              'Tanggal ini belum tiba. Izin dan sakit sudah bisa dicatat.',
            ),
            const SizedBox(height: 16),
          ],
          if (widget.admin && _today && holiday == null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    SegmentTabs(
                      labels: const ['QR Datang', 'QR Pulang'],
                      selected: kind == 'datang' ? 0 : 1,
                      onChanged: (index) => setState(
                        () => _kind = index == 0 ? 'datang' : 'pulang',
                      ),
                    ),
                    const SizedBox(height: 12),
                    GateQr(
                      key: ValueKey('$kind $settings'),
                      api: widget.api,
                      kind: kind,
                      hours: kind == 'datang'
                          ? 'Dibuka ${_dotted(settings['datang_mulai'])}–${_dotted(settings['datang_tutup'])} WIB. Terlambat setelah ${_dotted(settings['datang_batas'])}.'
                          : 'Dibuka ${_dotted(settings['pulang_mulai'])}–${_dotted(settings['pulang_tutup'])} WIB.',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          CountTiles(
            [
              for (final (key, label, color) in [
                ('', 'Semua', Brand.ink),
                for (final status in AttendanceStatus.values)
                  (status.name, status.label, status.color),
                (
                  'belum',
                  _today ? 'Belum datang' : 'Tanpa catatan',
                  Brand.muted,
                ),
                ('pulang', 'Sudah pulang', Brand.blue),
                ('belum_pulang', 'Belum pulang', Brand.line),
              ])
                (
                  key: key,
                  label: label,
                  value: inClass.where((row) => _matches(row, key)).length,
                  color: color,
                ),
            ],
            selected: _filter,
            onSelected: (key) => setState(() {
              _filter = key;
              _limit = 30;
            }),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue:
                      classes.length > 1 && classes.containsKey(_class)
                      ? _class
                      : '',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Kelas'),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(
                        classes.length == 1
                            ? classes.values.single
                            : 'Semua kelas',
                      ),
                    ),
                    if (classes.length > 1)
                      for (final entry in classes.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                  ],
                  onChanged: (value) => setState(() {
                    _class = value ?? '';
                    _limit = 30;
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _search,
                  decoration: const InputDecoration(labelText: 'Cari siswa'),
                  onChanged: (_) => setState(() => _limit = 30),
                ),
              ),
            ],
          ),
          if (widget.admin &&
              missing > 0 &&
              arrivalClosed &&
              !_ahead &&
              holiday == null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _markAbsent(missing),
                  child: Text('Tandai $missing siswa tersisa Alpa'),
                ),
              ),
            ),
          const SizedBox(height: 12),
          if (shown.isEmpty)
            const EmptyState(
              icon: Icons.groups_outlined,
              title: 'Tidak ada siswa untuk pilihan ini.',
            ),
          if (shown.isNotEmpty)
            GroupCard([
              for (final row in shown.take(_limit))
                ListTile(
                  leading: AvatarInisial(valueOf(row, 'siswa'), radius: 20),
                  title: Text(
                    valueOf(row, 'siswa'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_detail(row), style: const TextStyle(fontSize: 12)),
                      const SizedBox(height: 4),
                      StatusBadge(status: parseStatus(row['status_absensi'])),
                    ],
                  ),
                  trailing: widget.admin
                      ? IconButton(
                          tooltip: 'Ubah catatan ${valueOf(row, 'siswa')}',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: _busy ? null : () => _edit(row),
                        )
                      : null,
                ),
            ]),
          if (shown.length > _limit)
            TextButton(
              onPressed: () => setState(() => _limit += 30),
              child: Text('Tampilkan ${shown.length - _limit} siswa lagi'),
            ),
        ],
      );
    },
  );

  static String _detail(RowData row) {
    final lateMinutes = (row['menit_terlambat'] as num?)?.toInt() ?? 0;
    return [
      valueOf(row, 'kelas'),
      if (row['jam_datang'] != null)
        'Datang ${_clock(row['jam_datang'])}${lateMinutes > 0 ? ' (telat $lateMinutes menit)' : ''}',
      if (row['jam_datang'] != null) 'Pulang ${_clock(row['jam_pulang'])}',
      valueOf(row, 'keterangan'),
    ].where((part) => part.isNotEmpty).join(' · ');
  }
}

/// QR gerbang yang terus berganti mengikuti jeda dari server.
class GateQr extends StatefulWidget {
  const GateQr({
    super.key,
    required this.api,
    required this.kind,
    this.hours = '',
  });
  final SchoolApi api;
  final String kind;

  /// Jam buka, ditampilkan bersama QR. Saat tutup, pesan server sudah memuatnya.
  final String hours;
  @override
  State<GateQr> createState() => _GateQrState();
}

class _GateQrState extends State<GateQr> {
  final _code = ValueNotifier<String?>(null);
  final _message = ValueNotifier<String>('Menyiapkan QR…');
  Timer? _timer;
  bool _awake = false;

  @override
  void initState() {
    super.initState();
    unawaited(_rotate());
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_wake(false));
    _code.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _wake(bool enabled) async {
    if (_awake == enabled) return;
    _awake = enabled;
    try {
      await WakelockPlus.toggle(enable: enabled);
    } catch (_) {}
  }

  Future<void> _rotate() async {
    var wait = 2000;
    try {
      final result = await widget.api.call('tokenGerbang', {
        'jenis': widget.kind,
      });
      if (!mounted) return;
      wait = (result['refreshAfterMs'] as num?)?.toInt() ?? 5000;
      _code.value = jsonEncode({
        'gerbang': widget.kind,
        'token': result['token'],
      });
      unawaited(_wake(true));
    } catch (error) {
      if (!mounted) return;
      _code.value = null;
      _message.value = apiError(error);
      // Gerbang belum buka atau sudah tutup, jadi cukup diperiksa sesekali.
      if (error is SchoolError && error.code == 'failed-precondition') {
        wait = 20000;
        unawaited(_wake(false));
      }
    }
    if (mounted) {
      _timer = Timer(Duration(milliseconds: wait), () => unawaited(_rotate()));
    }
  }

  Widget _live(double size) => ValueListenableBuilder<String?>(
    valueListenable: _code,
    builder: (context, code, child) => code != null
        ? QrDisplay(data: code, size: size)
        : ValueListenableBuilder<String>(
            valueListenable: _message,
            builder: (context, message, child) => Padding(
              padding: const EdgeInsets.all(20),
              child: Text(message, textAlign: TextAlign.center),
            ),
          ),
  );

  Future<void> _fullscreen() => showDialog<void>(
    context: context,
    builder: (context) => Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.kind == 'datang' ? 'Absen datang' : 'Absen pulang',
          ),
        ),
        body: Center(
          child: LayoutBuilder(
            builder: (context, box) =>
                _live(math.min(box.maxWidth, box.maxHeight) * .85),
          ),
        ),
      ),
    ),
  );

  Future<void> _copy() async {
    final code = _code.value;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) showAppSnackbar(context, 'Kode demo disalin.');
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          border: Border.all(color: Brand.line),
          borderRadius: BorderRadius.circular(20),
        ),
        child: _live(230),
      ),
      ValueListenableBuilder<String?>(
        valueListenable: _code,
        builder: (context, code, child) => code == null
            ? const SizedBox.shrink()
            : Column(
                children: [
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _fullscreen,
                        icon: const Icon(Icons.fullscreen_outlined),
                        label: const Text('Layar penuh'),
                      ),
                      if (demoMode)
                        TextButton(
                          onPressed: _copy,
                          child: const Text('Salin kode demo'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(widget.hours, textAlign: TextAlign.center),
                ],
              ),
      ),
    ],
  );
}

/// Ringkasan datang dan pulang hari ini di beranda siswa.
class GateStudentCard extends StatelessWidget {
  const GateStudentCard({super.key, required this.data, this.onScan});
  final RowData data;

  /// Kosong bila halaman sudah punya tombol pindai sendiri.
  final VoidCallback? onScan;

  @override
  Widget build(BuildContext context) {
    final settings = Map<String, dynamic>.from(data['pengaturan'] as Map);
    final today = data['hari_ini'] is Map
        ? Map<String, dynamic>.from(data['hari_ini'] as Map)
        : <String, dynamic>{};
    final status = parseStatus(today['status_absensi']);
    final lateMinutes = (today['menit_terlambat'] as num?)?.toInt() ?? 0;
    final absent = status != null && today['jam_datang'] == null;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.sensor_door_outlined),
        title: Text(
          absent
              ? 'Hari ini tercatat ${status.label}'
              : 'Datang ${_clock(today['jam_datang'])} · Pulang ${_clock(today['jam_pulang'])}',
        ),
        subtitle: Text(
          absent
              ? valueOf(today, 'keterangan')
              : lateMinutes > 0
              ? 'Terlambat $lateMinutes menit'
              : 'Datang ${_dotted(settings['datang_mulai'])}–${_dotted(settings['datang_batas'])}, pulang ${_dotted(settings['pulang_mulai'])}–${_dotted(settings['pulang_tutup'])} WIB',
        ),
        trailing: onScan == null || absent || today['jam_pulang'] != null
            ? null
            : TextButton(onPressed: onScan, child: const Text('Pindai')),
      ),
    );
  }
}

Future<String?> _pickTime(BuildContext context, String? current) async {
  final parts = (current ?? '07:00').split(':');
  final picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(
      hour: int.parse(parts.first),
      minute: int.parse(parts.last),
    ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
      child: child ?? const SizedBox.shrink(),
    ),
  );
  if (picked == null) return null;
  return '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
}

class _TimeTile extends StatelessWidget {
  const _TimeTile({
    required this.label,
    required this.value,
    required this.onChanged,
    this.onClear,
  });
  final String label;
  final String? value;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutlinedButton(
          onPressed: onChanged == null
              ? null
              : () async {
                  final picked = await _pickTime(context, value);
                  if (picked != null) onChanged!(picked);
                },
          child: Text(value == null ? 'Pilih jam' : _dotted(value)),
        ),
        if (value != null && onClear != null)
          IconButton(
            onPressed: onChanged == null ? null : onClear,
            tooltip: 'Kosongkan $label',
            icon: const Icon(Icons.close_outlined),
          ),
      ],
    ),
  );
}

/// Hasil pencatatan izin beberapa hari untuk admin.
String leaveMessage(String status, RowData result) {
  int count(String key) => (result[key] as num?)?.toInt() ?? 0;
  return [
    status == 'belum'
        ? 'Izin ${count('hari')} hari dihapus.'
        : '${parseStatus(status)!.label} dicatat untuk ${count('hari')} hari sekolah.',
    if (count('dilewati') > 0)
      '${count('dilewati')} hari dilewati karena siswa sudah datang.',
    if (count('sesi_diubah') > 0)
      'Alpa pada ${count('sesi_diubah')} pelajaran ikut diperbarui.',
    if (count('sesi_dibatalkan') > 0)
      'Izin pada ${count('sesi_dibatalkan')} pelajaran dibatalkan. Periksa absensinya.',
  ].join(' ');
}

class _GateDialog extends StatefulWidget {
  const _GateDialog({required this.api, required this.row, required this.date});
  final SchoolApi api;
  final RowData row;
  final String date;
  @override
  State<_GateDialog> createState() => _GateDialogState();
}

class _GateDialogState extends State<_GateDialog> {
  late final _note = TextEditingController(
    text: valueOf(widget.row, 'keterangan'),
  );
  late String _status = switch (widget.row['status_absensi']) {
    'izin' => 'izin',
    'sakit' => 'sakit',
    'alpa' => 'alpa',
    _ => _ahead ? 'izin' : 'datang',
  };
  late String? _arrival =
      _time(widget.row['jam_datang']) ??
      (widget.date == dateKey(toWib())
          ? toWib().toIso8601String().substring(11, 16)
          : null);
  late String? _leave = _time(widget.row['jam_pulang']);

  /// Hari terakhir izin. Kosong berarti hanya satu hari.
  DateTime? _until;
  String? _error;
  bool _busy = false;

  static const _leaves = {'izin', 'sakit'};
  bool get _ahead => widget.date.compareTo(dateKey(toWib())) > 0;
  bool get _cancelsLeave =>
      _leaves.contains(widget.row['status_absensi']) &&
      !_leaves.contains(_status);

  /// Izin dapat dicatat atau dihapus untuk beberapa hari sekaligus.
  bool get _ranged =>
      _leaves.contains(_status) || (_status == 'belum' && _cancelsLeave);

  Future<void> _pickUntil() async {
    final start = DateTime.parse(widget.date);
    final now = toWib();
    final limit = DateTime(now.year, now.month, now.day + 31);
    final longest = DateTime(start.year, start.month, start.day + 30);
    final picked = await showDatePicker(
      context: context,
      initialDate: _until ?? start,
      firstDate: start,
      lastDate: longest.isAfter(limit) ? limit : longest,
    );
    if (picked != null && mounted) {
      setState(() => _until = picked == start ? null : picked);
    }
  }

  static String? _time(Object? value) =>
      value is num ? toWib(value).toIso8601String().substring(11, 16) : null;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_ranged && _until != null) {
        final result = await widget.api.call('simpanIzin', {
          'id_siswa': widget.row['id_siswa'],
          'dari': widget.date,
          'sampai': dateKey(_until!),
          'status': _status,
          if (_status != 'belum') 'keterangan': _note.text,
        });
        if (mounted) Navigator.pop(context, leaveMessage(_status, result));
        return;
      }
      final result = await widget.api.call('simpanGerbang', {
        'id_siswa': widget.row['id_siswa'],
        'tanggal': widget.date,
        'status': _status,
        if (_status == 'datang') 'jam_datang': _arrival,
        if (_status == 'datang') 'jam_pulang': _leave,
        'keterangan': _note.text,
      });
      if (mounted) {
        int count(String key) => (result[key] as num?)?.toInt() ?? 0;
        final updated = count('sesi_diubah');
        final cancelled = count('sesi_dibatalkan');
        Navigator.pop(
          context,
          updated > 0
              ? 'Tersimpan. Alpa pada $updated pelajaran ikut diperbarui.'
              : cancelled > 0
              ? 'Tersimpan. Izin pada $cancelled pelajaran dibatalkan. Periksa absensinya.'
              : 'Catatan disimpan.',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = apiError(error);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(valueOf(widget.row, 'siswa')),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _status,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Status'),
          items: [
            for (final entry in {
              if (!_ahead) 'datang': 'Datang',
              'izin': 'Izin',
              'sakit': 'Sakit',
              if (!_ahead) 'alpa': 'Alpa',
              if (widget.row['status_absensi'] != null)
                'belum': 'Hapus catatan',
            }.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: _busy
              ? null
              : (value) => setState(() {
                  _status = value ?? _status;
                  _error = null;
                }),
        ),
        if (_status == 'datang') ...[
          _TimeTile(
            label: 'Jam datang',
            value: _arrival,
            onChanged: _busy
                ? null
                : (value) => setState(() => _arrival = value),
          ),
          _TimeTile(
            label: 'Jam pulang',
            value: _leave,
            onChanged: _busy ? null : (value) => setState(() => _leave = value),
            onClear: () => setState(() => _leave = null),
          ),
        ],
        if (_ranged) ...[
          const SizedBox(height: 16),
          InputDecorator(
            decoration: InputDecoration(
              labelText: 'Sampai tanggal',
              helperText: _until == null
                  ? 'Hanya ${longDate(DateTime.parse(widget.date))}.'
                  : 'Hari libur dan hari tanpa sekolah dilewati.',
              helperMaxLines: 2,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(longDate(_until ?? DateTime.parse(widget.date))),
                ),
                if (_until != null)
                  IconButton(
                    tooltip: 'Jadikan satu hari',
                    onPressed: _busy
                        ? null
                        : () => setState(() => _until = null),
                    icon: const Icon(Icons.close_outlined),
                  ),
                IconButton(
                  tooltip: 'Pilih tanggal akhir',
                  onPressed: _busy ? null : _pickUntil,
                  icon: const Icon(Icons.calendar_today_outlined),
                ),
              ],
            ),
          ),
        ],
        if (_cancelsLeave)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Izin pada pelajaran hari itu ikut dibatalkan. Pelajaran yang sudah ditutup menjadi Alpa sampai dikoreksi.',
            ),
          ),
        if (_status != 'belum') ...[
          const SizedBox(height: 16),
          TextField(
            controller: _note,
            enabled: !_busy,
            decoration: InputDecoration(
              labelText: _status == 'izin' || _status == 'sakit'
                  ? 'Keterangan *'
                  : 'Keterangan',
              helperMaxLines: 3,
              helperText: switch (_status) {
                'datang' => 'Wajib diisi jika pulang lebih awal.',
                'izin' || 'sakit' =>
                  'Alpa otomatis pada pelajaran hari itu ikut berubah.',
                _ => null,
              },
            ),
          ),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: Text(_busy ? 'Menyimpan…' : 'Simpan'),
      ),
    ],
  );
}

class _GateSettingsDialog extends StatefulWidget {
  const _GateSettingsDialog({required this.api, required this.settings});
  final SchoolApi api;
  final RowData settings;
  @override
  State<_GateSettingsDialog> createState() => _GateSettingsDialogState();
}

class _GateSettingsDialogState extends State<_GateSettingsDialog> {
  static const _labels = {
    'datang_mulai': 'Datang dibuka',
    'datang_batas': 'Batas tepat waktu',
    'datang_tutup': 'Datang ditutup',
    'pulang_mulai': 'Pulang dibuka',
    'pulang_tutup': 'Pulang ditutup',
  };
  late final Map<String, String> _times = {
    for (final key in _labels.keys) key: valueOf(widget.settings, key),
  };
  late final Set<int> _days = {
    for (final day in widget.settings['hari_aktif'] as List)
      (day as num).toInt(),
  };
  String? _error;
  bool _busy = false;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.call('simpanPengaturanGerbang', {
        ..._times,
        'hari_aktif': _days.toList()..sort(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = apiError(error);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Atur jam gerbang'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in _labels.entries)
          _TimeTile(
            label: entry.value,
            value: _times[entry.key],
            onChanged: _busy
                ? null
                : (value) => setState(() => _times[entry.key] = value),
          ),
        const SizedBox(height: 8),
        const Text('Hari sekolah'),
        Wrap(
          spacing: 6,
          children: [
            for (final day in const [1, 2, 3, 4, 5, 6, 0])
              FilterChip(
                label: Text(weekdays[day]),
                selected: _days.contains(day),
                onSelected: _busy
                    ? null
                    : (selected) => setState(
                        () => selected ? _days.add(day) : _days.remove(day),
                      ),
              ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: Text(_busy ? 'Menyimpan…' : 'Simpan'),
      ),
    ],
  );
}
