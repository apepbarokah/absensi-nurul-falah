import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../auth_service.dart';
import '../core/widgets/app_widgets.dart';
import '../core/widgets/responsive_data.dart';
import 'attendance_screen.dart';
import 'report_export.dart';
import 'school_api.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({
    super.key,
    required this.api,
    required this.account,
    this.student = false,
  });
  final SchoolApi api;
  final Account account;
  final bool student;
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _now = toWib();
  late String _from = dateKey(DateTime.utc(_now.year, _now.month));
  late String _until = dateKey(_now);
  final _status = <AttendanceStatus>{};
  String _class = '', _subject = '';
  final _search = TextEditingController();
  int _sort = 0;
  String _period = 'Bulan ini';
  int _tab = 0, _page = 0;
  bool _exporting = false;
  String _grouping = 'Per sesi';
  late Future<RowData> _future = _load();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  RowData get _filters => {
    'dari': _from,
    'sampai': _until,
    'kelas': _class,
    'mapel': _subject,
    'status': _status.map((status) => status.name).toList(),
  };
  Future<RowData> _load() async {
    final data = await Future.wait([
      widget.api.call('rekapAbsensi', _filters),
      widget.api.call('filterRekap'),
    ]);
    return {...data.first, 'options': data.last};
  }

  void _refresh() => setState(() {
    _page = 0;
    _future = _load();
  });
  Future<void> _pickPeriod(String? period) async {
    if (period == null) return;
    final current = DateTime.utc(_now.year, _now.month, _now.day);
    if (period == 'Kustom') {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(_now.year - 4),
        lastDate: DateTime(_now.year + 1),
      );
      if (range == null || !mounted) return;
      _from = dateKey(range.start);
      _until = dateKey(range.end);
    } else {
      final start = switch (period) {
        'Hari ini' => current,
        'Minggu ini' => current.subtract(Duration(days: current.weekday - 1)),
        'Semester ini' => DateTime.utc(_now.year, _now.month <= 6 ? 1 : 7),
        'Tahun ajaran' => DateTime.utc(
          _now.month < 7 ? _now.year - 1 : _now.year,
          7,
        ),
        _ => DateTime.utc(_now.year, _now.month),
      };
      _from = dateKey(start);
      _until = dateKey(current);
    }
    _period = period;
    _refresh();
  }

  Future<void> _export(
    List<RowData> data,
    String kind, {
    String? student,
  }) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      if (kind == 'pdf') {
        final bytes = await createAttendancePdf(
          data,
          from: _from,
          until: _until,
          student: student,
        );
        if (!mounted) return;
        if (student == null) {
          await Printing.sharePdf(bytes: bytes, filename: 'rekap-$_from.pdf');
        } else {
          await Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (context) => Scaffold(
                appBar: AppBar(title: const Text('Pratinjau rapor')),
                body: PdfPreview(build: (format) => bytes),
              ),
            ),
          );
        }
      } else {
        final bytes = createAttendanceExcel(data, from: _from, until: _until);
        if (!mounted) return;
        final anchor = context.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                bytes,
                name: 'rekap-$_from.xlsx',
                mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              ),
            ],
            fileNameOverrides: ['rekap-$_from.xlsx'],
            sharePositionOrigin: anchor == null
                ? null
                : anchor.localToGlobal(Offset.zero) & anchor.size,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        showAppSnackbar(
          context,
          'Ekspor gagal. Persempit periode atau coba lagi.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _filter(
    String label,
    String current,
    List<RowData> options,
    ValueChanged<String> onChange,
  ) => SizedBox(
    width: 180,
    child: DropdownButtonFormField<String>(
      initialValue: current,
      decoration: InputDecoration(labelText: label),
      isExpanded: true,
      items: [
        const DropdownMenuItem(value: '', child: Text('Semua')),
        for (final option in options)
          DropdownMenuItem(
            value: valueOf(option, 'id'),
            child: Text(
              valueOf(option, 'nama'),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (value) {
        onChange(value ?? '');
        _refresh();
      },
    ),
  );
  Future<void> _session(String id) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Detail sesi')),
          body: SessionScreen(
            api: widget.api,
            id: id,
            role: widget.account.role,
            uid: widget.account.user.uid,
          ),
        ),
      ),
    );
    if (mounted) _refresh();
  }

  List<Widget> _cards(List<RowData> data) => [
    for (final row in data)
      _ReportRow(
        title: _reportDate(toWib(row['tanggal'])),
        detail: "${valueOf(row, 'mapel')} · ${clockWib(row['jam_absen'])}",
        leading: const CircleAvatar(
          radius: 16,
          backgroundColor: Color(0xFFEFF4FF),
          child: Icon(Icons.event_outlined, size: 17, color: Color(0xFF34548F)),
        ),
        trailing: _ReportBadge(status: parseStatus(row['status_absensi'])),
        onTap: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(valueOf(row, 'mapel')),
            content: Text(
              '${valueOf(row, 'guru')} · ${valueOf(row, 'kelas')}\n${valueOf(row, 'keterangan')}',
            ),
            actions: [
              if (row['lampiran'] != null)
                TextButton(
                  onPressed: () =>
                      shareAttachment(context, widget.api, valueOf(row, 'id')),
                  child: const Text('Buka lampiran'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Tutup'),
              ),
            ],
          ),
        ),
      ),
  ];
  @override
  Widget build(BuildContext context) => FeatureData(
    future: _future,
    onRetry: _refresh,
    builder: (data) {
      final records = rows(data)
        ..sort((a, b) => (b['tanggal'] as num).compareTo(a['tanggal'] as num));
      final options = Map<String, dynamic>.from(data['options'] as Map);
      final students = grouped(records, 'id_siswa').values
          .where(
            (list) => valueOf(
              list.first,
              'siswa',
            ).toLowerCase().contains(_search.text.trim().toLowerCase()),
          )
          .toList();
      final classes = records
          .map((row) => valueOf(row, 'kelas'))
          .where((name) => name.isNotEmpty)
          .toSet();
      students.sort((a, b) {
        final byName = valueOf(
          a.first,
          'siswa',
        ).compareTo(valueOf(b.first, 'siswa'));
        return switch (_sort) {
          1 => -byName,
          2 => presence(b).compareTo(presence(a)),
          3 => presence(a).compareTo(presence(b)),
          _ => byName,
        };
      });
      final sessions = grouped(records, 'id_sesi').values.toList();
      final periods = <String, List<List<RowData>>>{};
      for (final session in sessions) {
        final date = toWib(session.first['tanggal']);
        final key = switch (_grouping) {
          'Mingguan' =>
            'Mulai ${dateKey(date.subtract(Duration(days: date.weekday - 1)))}',
          'Bulanan' => dateKey(date).substring(0, 7),
          _ => dateKey(date),
        };
        (periods[key] ??= []).add(session);
      }
      final shown = widget.student
          ? records.length
          : (_tab == 0
                ? students.length
                : _grouping == 'Per sesi'
                ? sessions.length
                : periods.length);
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        children: [
          Text(
            widget.student ? 'Riwayat kehadiran' : 'Rekap kehadiran',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (!widget.student)
            Text(
              "${classes.length == 1 ? '${classes.single} \u00b7 ' : ''}${grouped(records, 'id_siswa').length} siswa",
            ),
          const SizedBox(height: 16),
          if (!widget.student)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text(
                      _from == _until
                          ? _from.split('-').reversed.join('/')
                          : 'Pilih tanggal',
                    ),
                    onPressed: () async {
                      final selected = await showDatePicker(
                        context: context,
                        initialDate: DateTime.tryParse(_from) ?? _now,
                        firstDate: DateTime(_now.year - 4),
                        lastDate: DateTime(_now.year + 1),
                      );
                      if (selected == null || !mounted) return;
                      _from = _until = dateKey(selected);
                      _period = 'Kustom';
                      _refresh();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _search,
                    decoration: const InputDecoration(
                      labelText: 'Cari siswa',
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {
                      _tab = 0;
                      _page = 0;
                    }),
                  ),
                ),
              ],
            ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            title: const Text('Filter dan opsi'),
            children: [
              FilterBar(
                filters: [
                  SizedBox(
                    width: 180,
                    child: DropdownButtonFormField<String>(
                      initialValue: _period,
                      decoration: const InputDecoration(labelText: 'Periode'),
                      items: [
                        for (final option in [
                          'Hari ini',
                          'Minggu ini',
                          'Bulan ini',
                          'Semester ini',
                          'Tahun ajaran',
                          'Kustom',
                        ])
                          DropdownMenuItem(value: option, child: Text(option)),
                      ],
                      onChanged: _pickPeriod,
                    ),
                  ),
                  if (!widget.student)
                    _filter(
                      'Kelas',
                      _class,
                      rows({'rows': options['kelas']}),
                      (value) => _class = value,
                    ),
                  _filter(
                    'Mata pelajaran',
                    _subject,
                    rows({'rows': options['mapel']}),
                    (value) => _subject = value,
                  ),
                  if (!widget.student)
                    SizedBox(
                      width: 180,
                      child: DropdownButtonFormField<int>(
                        initialValue: _sort,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Urutkan siswa',
                        ),
                        items: const [
                          DropdownMenuItem(value: 0, child: Text('Nama A-Z')),
                          DropdownMenuItem(value: 1, child: Text('Nama Z-A')),
                          DropdownMenuItem(
                            value: 2,
                            child: Text('Kehadiran tertinggi'),
                          ),
                          DropdownMenuItem(
                            value: 3,
                            child: Text('Kehadiran terendah'),
                          ),
                        ],
                        onChanged: (value) => setState(() {
                          _sort = value ?? 0;
                          _page = 0;
                        }),
                      ),
                    ),
                  if (!widget.student && records.isNotEmpty) ...[
                    FilledButton.icon(
                      onPressed: _exporting
                          ? null
                          : () => _export(records, 'pdf'),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('Ekspor PDF'),
                    ),
                    FilledButton.icon(
                      onPressed: _exporting
                          ? null
                          : () => _export(records, 'excel'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF177846),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.table_chart_outlined),
                      label: const Text('Ekspor Excel'),
                    ),
                  ],
                ],
                appliedFilters: [Chip(label: Text('$_from – $_until'))],
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final status in AttendanceStatus.values)
                    FilterChip(
                      label: Text(status.label),
                      selected: _status.contains(status),
                      onSelected: (checked) {
                        if (checked) {
                          _status.add(status);
                        } else {
                          _status.remove(status);
                        }
                        _refresh();
                      },
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (records.isEmpty)
            EmptyState(
              icon: Icons.inbox_outlined,
              title: widget.student
                  ? 'Belum ada riwayat kehadiran.'
                  : 'Belum ada catatan kehadiran.',
              detail: 'Pilih periode atau ubah filter.',
            ),
          if (records.isNotEmpty) ...[
            if (widget.student) ...[
              _ReportTotals(records: records),
              const SizedBox(height: 12),
              ..._cards(records.skip(_page * 20).take(20).toList()),
            ] else ...[
              Wrap(
                spacing: 8,
                children: [
                  for (final (index, label) in [
                    'Per siswa',
                    'Per sesi',
                    'Statistik',
                  ].indexed)
                    ChoiceChip(
                      label: Text(label),
                      selected: _tab == index,
                      onSelected: (_) => setState(() {
                        _tab = index;
                        _page = 0;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_tab == 0) ...[
                _ReportTotals(records: records),
                const SizedBox(height: 12),
                if (students.isEmpty) const Text('Nama siswa tidak ditemukan.'),
                for (final list in students.skip(_page * 20).take(20))
                  _ReportRow(
                    title: valueOf(list.first, 'siswa'),
                    detail: [
                      valueOf(list.first, 'kelas'),
                      valueOf(list.first, 'nisn'),
                    ].where((part) => part.isNotEmpty).join(' · '),
                    leading: AvatarInisial(
                      valueOf(list.first, 'siswa'),
                      radius: 16,
                    ),
                    trailing: list.length == 1
                        ? _ReportBadge(
                            status: parseStatus(list.first['status_absensi']),
                          )
                        : _ReportBadge(
                            label: "${(presence(list) * 100).round()}%",
                          ),
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(valueOf(list.first, 'siswa')),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('H/T/I/S/A ${_counts(list)}'),
                            PersentaseBar(fraction: presence(list)),
                            Text(group(presence(list))),
                          ],
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Tutup'),
                          ),
                          TextButton(
                            onPressed: _exporting
                                ? null
                                : () {
                                    Navigator.pop(context);
                                    _export(
                                      list,
                                      'pdf',
                                      student: valueOf(list.first, 'siswa'),
                                    );
                                  },
                            child: const Text('Pratinjau rapor'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              if (_tab == 1 && widget.account.role == AppRole.admin)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final choice in [
                      'Per sesi',
                      'Harian',
                      'Mingguan',
                      'Bulanan',
                    ])
                      ChoiceChip(
                        label: Text(choice),
                        selected: _grouping == choice,
                        onSelected: (_) => setState(() {
                          _grouping = choice;
                          _page = 0;
                        }),
                      ),
                  ],
                ),
              if (_tab == 1 && _grouping != 'Per sesi')
                for (final entry in periods.entries.skip(_page * 20).take(20))
                  Card(
                    child: ExpansionTile(
                      title: Text(entry.key),
                      subtitle: Text(
                        '${entry.value.length} sesi · H/T/I/S/A ${_counts(entry.value.expand((session) => session).toList())}',
                      ),
                      children: [
                        for (final session in entry.value)
                          ListTile(
                            title: Text(
                              '${session.first['mapel']} · ${session.first['kelas']}',
                            ),
                            subtitle: Text(
                              dateKey(toWib(session.first['tanggal'])),
                            ),
                            onTap: () =>
                                _session(valueOf(session.first, 'id_sesi')),
                          ),
                      ],
                    ),
                  ),
              if (_tab == 1 && _grouping == 'Per sesi')
                for (final list in sessions.skip(_page * 20).take(20))
                  Card(
                    child: ListTile(
                      title: Text(
                        '${dateKey(toWib(list.first['tanggal']))} · ${list.first['mapel']}',
                      ),
                      subtitle: Text(
                        '${list.first['kelas']} · ${list.first['guru']} · H/T/I/S/A ${_counts(list)}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _session(valueOf(list.first, 'id_sesi')),
                    ),
                  ),
              if (_tab == 2) AttendanceCharts(records: records),
            ],
            if ((widget.student || _tab != 2) && shown > 20)
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  TextButton(
                    onPressed: _page > 0 ? () => setState(() => _page--) : null,
                    child: const Text('Sebelumnya'),
                  ),
                  TextButton(
                    onPressed: (_page + 1) * 20 < shown
                        ? () => setState(() => _page++)
                        : null,
                    child: const Text('Berikutnya'),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            const Text(
              'Kehadiran = (Hadir + Terlambat) ÷ semua catatan yang ditampilkan.',
            ),
          ],
        ],
      );
    },
  );
}

String _counts(List<RowData> data) => AttendanceStatus.values
    .map((s) => data.where((r) => r['status_absensi'] == s.name).length)
    .join('/');

String _reportDate(DateTime date) {
  const months = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];
  return '${weekdays[date.weekday % 7]}, ${date.day} ${months[date.month - 1]} ${date.year}';
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({
    required this.title,
    required this.detail,
    required this.leading,
    required this.trailing,
    required this.onTap,
  });

  final String title;
  final String detail;
  final Widget leading;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0xFFEAF0F8))),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 2),
      minTileHeight: 54,
      horizontalTitleGap: 10,
      leading: leading,
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
      subtitle: Text(
        detail,
        style: const TextStyle(color: Color(0xFF536784), fontSize: 12),
      ),
      trailing: trailing,
      onTap: onTap,
    ),
  );
}

class _ReportBadge extends StatelessWidget {
  const _ReportBadge({this.status, this.label});
  final AttendanceStatus? status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final tone = status?.color ?? const Color(0xFF164EE4);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(tone.withValues(alpha: .13), Colors.white),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Text(
          label ?? status?.label ?? 'Belum tercatat',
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

class _ReportTotals extends StatelessWidget {
  const _ReportTotals({required this.records});
  final List<RowData> records;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final record in records) {
      final status = valueOf(record, 'status_absensi');
      counts.update(status, (count) => count + 1, ifAbsent: () => 1);
    }
    final statuses = AttendanceStatus.values
        .where(
          (status) =>
              status != AttendanceStatus.terlambat ||
              counts.containsKey(status.name),
        )
        .toList();
    return LayoutBuilder(
      builder: (context, bounds) {
        final columns = statuses.length == 5 && bounds.maxWidth < 390
            ? 3
            : statuses.length;
        final tileWidth = (bounds.maxWidth - (columns - 1) * 6) / columns;
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final status in statuses)
              SizedBox(
                width: tileWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F7FF),
                    border: Border.all(color: const Color(0xFFEAF0FB)),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${counts[status.name] ?? 0}',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Row(
                          children: [
                            Icon(Icons.circle, size: 6, color: status.color),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                status.label,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF536784),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class AttendanceCharts extends StatelessWidget {
  const AttendanceCharts({super.key, required this.records});
  final List<RowData> records;
  @override
  Widget build(BuildContext context) {
    final perDate = grouped(records, 'tanggal').entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final perClass = grouped(records, 'kelas');
    final color = Theme.of(context).colorScheme.primary;
    if (records.isEmpty) {
      return const EmptyState(
        icon: Icons.bar_chart,
        title: 'Belum ada data statistik.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tren kehadiran',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                const Text('Persentase berdasarkan hari dengan catatan'),
                const SizedBox(height: 18),
                SizedBox(
                  height: 172,
                  child: LayoutBuilder(
                    builder: (context, size) {
                      final width = ((size.maxWidth - 4) / perDate.length * .62)
                          .clamp(1.0, 32.0);
                      return BarChart(
                        BarChartData(
                          minY: 0,
                          maxY: 100,
                          alignment: BarChartAlignment.spaceAround,
                          gridData: const FlGridData(show: false),
                          borderData: FlBorderData(show: false),
                          titlesData: const FlTitlesData(show: false),
                          barGroups: [
                            for (final (index, entry) in perDate.indexed)
                              BarChartGroupData(
                                x: index,
                                barRods: [
                                  BarChartRodData(
                                    toY: presence(entry.value) * 100,
                                    width: width,
                                    color: index == perDate.length - 1
                                        ? color
                                        : color.withValues(alpha: .22),
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(6),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      dateKey(toWib(num.parse(perDate.first.key))),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    if (perDate.length > 1)
                      Text(
                        dateKey(toWib(num.parse(perDate.last.key))),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        const SectionHeader('Perbandingan antar kelas'),
        for (final entry in perClass.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.key),
                PersentaseBar(fraction: presence(entry.value)),
              ],
            ),
          ),
        const SizedBox(height: 20),
        const SectionHeader('Distribusi status'),
        Wrap(
          spacing: 8,
          children: [
            for (final status in AttendanceStatus.values)
              Chip(
                avatar: Icon(status.icon, color: status.color),
                label: Text(
                  '${status.label} ${records.where((row) => row['status_absensi'] == status.name).length}',
                ),
              ),
          ],
        ),
      ],
    );
  }
}
