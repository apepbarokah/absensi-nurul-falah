import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../auth_service.dart';
import '../core/app_theme.dart';
import '../core/widgets/app_widgets.dart';
import '../core/widgets/motion.dart';
import '../core/widgets/segment_tabs.dart';
import '../core/widgets/tiles.dart';
import 'attendance_screen.dart';
import 'charts.dart';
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
      _records(),
      widget.api.call('filterRekap'),
    ]);
    return {...data.first, 'options': data.last};
  }

  /// Bila rincian terlalu besar, server mengirim jumlah per siswa saja.
  Future<RowData> _records() async {
    try {
      return await widget.api.call('rekapAbsensi', _filters);
    } on SchoolError catch (error) {
      if (error.code != 'resource-exhausted' || widget.student) rethrow;
      return widget.api.call('rekapAbsensi', {..._filters, 'ringkas': true});
    }
  }

  ReportInfo _info(RowData options, {bool student = false}) {
    String name(String key, String id) => valueOf(
      rows({'rows': options[key]})
          .firstWhere((row) => row['id'] == id, orElse: () => {}),
      'nama',
    );
    return ReportInfo(
      from: _from,
      until: _until,
      filters: [
        if (_subject.isNotEmpty) name('mapel', _subject),
        if (!student && _status.isNotEmpty)
          'Status ${_status.map((status) => status.label).join(', ')}',
      ].join(' · '),
      partial: !student && _status.isNotEmpty,
      principal: valueOf(options, 'kepala_sekolah'),
      homeroom: {
        for (final room in rows({'rows': options['kelas']}))
          valueOf(room, 'id'): valueOf(room, 'wali'),
      },
    );
  }

  void _refresh() => setState(() {
    _page = 0;
    _future = _load();
  });

  /// Rentang tanggal yang sedang ditampilkan.
  String get _range {
    final from = DateTime.parse(_from), until = DateTime.parse(_until);
    if (_from == _until) return longDate(from);
    // Bulan yang sama cukup ditulis sekali, mis. 1 – 25 Desember 2026.
    return from.year == until.year && from.month == until.month
        ? '${from.day} – ${longDate(until)}'
        : '${longDate(from)} – ${longDate(until)}';
  }

  int get _active =>
      (_class.isEmpty ? 0 : 1) + (_subject.isEmpty ? 0 : 1) + _status.length;

  Future<void> _filterSheet(RowData options) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => StatefulBuilder(
      builder: (context, redraw) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Filter', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            for (final field in [
              DropdownButtonFormField<String>(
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
                DropdownButtonFormField<int>(
                  initialValue: _sort,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Urutkan siswa'),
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
            ])
              Padding(padding: const EdgeInsets.only(bottom: 12), child: field),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final status in AttendanceStatus.values)
                  FilterChip(
                    label: Text(status.label),
                    selected: _status.contains(status),
                    onSelected: (checked) {
                      checked ? _status.add(status) : _status.remove(status);
                      _refresh();
                      redraw(() {});
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Selesai'),
            ),
          ],
        ),
      ),
    ),
  );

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
    String kind,
    RowData options, {
    String? student,
    bool details = true,
  }) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      if (kind == 'pdf') {
        // Rapor memuat semua status, apa pun filter yang dipilih di layar.
        final bytes = student == null
            ? await createAttendancePdf(data, _info(options))
            : await createStudentPdf(
                rows(
                  await widget.api.call('rekapAbsensi', {
                    ..._filters,
                    'status': <String>[],
                    'kelas': '',
                    'siswa': student,
                  }),
                ).where((row) => row['id_siswa'] == student).toList(),
                _info(options, student: true),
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
                // Laporan selalu A4. Pilihan kertas bawaan juga butuh
                // MaterialApp Flutter, sedangkan aplikasi memakai material_ui.
                body: PdfPreview(
                  build: (format) => bytes,
                  canChangePageFormat: false,
                  canChangeOrientation: false,
                  canDebug: false,
                  pdfFileName: 'rapor-$_from.pdf',
                ),
              ),
            ),
          );
        }
      } else {
        final bytes = createAttendanceExcel(
          data,
          _info(options),
          details: details,
        );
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
  ) => DropdownButtonFormField<String>(
    initialValue: current,
    decoration: InputDecoration(labelText: label),
    isExpanded: true,
    items: [
      const DropdownMenuItem(value: '', child: Text('Semua')),
      for (final option in options)
        DropdownMenuItem(
          value: valueOf(option, 'id'),
          child: Text(valueOf(option, 'nama'), overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (value) {
      onChange(value ?? '');
      _refresh();
    },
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
            uid: widget.account.uid,
          ),
        ),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _periodSheet(String title, List<List<RowData>> sessions) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (context) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            for (final session in sessions)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${session.first['mapel']} · ${session.first['kelas']}',
                ),
                subtitle: Text(dateKey(toWib(session.first['tanggal']))),
                trailing: const Icon(Icons.chevron_right_outlined),
                onTap: () {
                  Navigator.pop(context);
                  _session(valueOf(session.first, 'id_sesi'));
                },
              ),
          ],
        ),
      );

  Widget _history(List<RowData> data) => GroupCard([
    for (final row in data)
      ListTile(
        leading: IconSlot(
          parseStatus(row['status_absensi'])?.icon ?? Icons.event_outlined,
          color: parseStatus(row['status_absensi'])?.color ?? Brand.muted,
        ),
        title: Text(_reportDate(toWib(row['tanggal'])), style: _bold),
        subtitle: Text(
          [
            valueOf(row, 'mapel'),
            if (arrivalClock(row) != '-') arrivalClock(row),
          ].join(' · '),
          style: _small,
        ),
        trailing: StatusBadge(status: parseStatus(row['status_absensi'])),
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
  ], indent: 56);

  Future<void> _studentSheet(List<RowData> list, RowData options) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (context) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                valueOf(list.first, 'siswa'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                '${valueOf(list.first, 'kelas')} · ${group(presence(list))}',
                style: const TextStyle(color: Brand.muted),
              ),
              const SizedBox(height: 14),
              PersentaseBar(fraction: presence(list)),
              const SizedBox(height: 14),
              _ReportTotals(records: list),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _exporting
                    ? null
                    : () {
                        Navigator.pop(context);
                        _export(
                          list,
                          'pdf',
                          options,
                          student: valueOf(list.first, 'id_siswa'),
                        );
                      },
                icon: const Icon(Icons.description_outlined),
                label: const Text('Pratinjau rapor'),
              ),
            ],
          ),
        ),
      );

  Widget _studentRow(List<RowData> list, RowData options) => ListTile(
    leading: AvatarInisial(valueOf(list.first, 'siswa'), radius: 20),
    title: Text(valueOf(list.first, 'siswa'), style: _bold),
    subtitle: Text(
      [
        valueOf(list.first, 'kelas'),
        valueOf(list.first, 'nisn'),
      ].where((part) => part.isNotEmpty).join(' · '),
      style: _small,
    ),
    trailing: countOf(list) == 1
        ? StatusBadge(status: parseStatus(list.first['status_absensi']))
        : SizedBox(
            width: 56,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${(presence(list) * 100).round()}%', style: _bold),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: 48,
                    child: LinearProgressIndicator(
                      value: presence(list),
                      minHeight: 4,
                      backgroundColor: Brand.page,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          ),
    onTap: () => _studentSheet(list, options),
  );

  Widget _sessionRow(List<RowData> list) => ListTile(
    title: Text(
      '${list.first['mapel']} · ${list.first['kelas']}',
      style: _bold,
    ),
    subtitle: Text('${list.first['guru']}\n${_breakdown(list)}', style: _small),
    isThreeLine: true,
    trailing: Text(
      '${countOf(list, {AttendanceStatus.hadir, AttendanceStatus.terlambat})}/${countOf(list)}\nhadir',
      textAlign: TextAlign.center,
      style: _bold,
    ),
    onTap: () => _session(valueOf(list.first, 'id_sesi')),
  );

  /// Judul kelompok dari kunci tanggal, minggu, atau bulan.
  String _periodTitle(String key) {
    if (_grouping == 'Bulanan') {
      final date = DateTime.parse('$key-01');
      return '${months[date.month - 1]} ${date.year}';
    }
    if (_grouping == 'Mingguan') {
      return 'Minggu ${longDate(DateTime.parse(key))}';
    }
    return _reportDate(DateTime.parse(key));
  }

  /// Satu tanggal satu kartu, supaya sesi mudah dicari.
  List<Widget> _byDate(List<List<RowData>> sessions) {
    final days = <String, List<List<RowData>>>{};
    for (final list in sessions) {
      (days[dateKey(toWib(list.first['tanggal']))] ??= []).add(list);
    }
    return [
      for (final entry in days.entries) ...[
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
          child: Text(
            _reportDate(DateTime.parse(entry.key)),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        GroupCard([
          for (final list in entry.value) _sessionRow(list),
        ], indent: 16),
      ],
    ];
  }

  /// Angka utama rekap: persentase hadir pada periode dan saringan ini.
  Widget _overview(List<RowData> records, int students) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CountUp(
                '${(presence(records) * 100).round()}%',
                style: const TextStyle(
                  fontSize: 40,
                  height: 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(child: Text('kehadiran')),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: presence(records),
            minHeight: 8,
            backgroundColor: Brand.page,
            borderRadius: BorderRadius.circular(4),
            semanticsLabel: 'Persentase kehadiran',
          ),
          const SizedBox(height: 10),
          Text(
            [
              _range,
              if (!widget.student) '$students siswa',
              '${countOf(records)} catatan',
            ].join(' · '),
            style: _small.copyWith(color: Brand.muted),
          ),
        ],
      ),
    ),
  );

  static const _periods = [
    'Hari ini',
    'Minggu ini',
    'Bulan ini',
    'Semester ini',
  ];

  @override
  Widget build(BuildContext context) => FeatureData(
    future: _future,
    onRetry: _refresh,
    builder: (data) {
      final compact = data['ringkas'] == true;
      final records = rows(data);
      if (!compact) {
        records.sort(
          (a, b) => (b['tanggal'] as num).compareTo(a['tanggal'] as num),
        );
      }
      final tab = compact ? 0 : _tab;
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
      final sessions = compact
          ? <List<RowData>>[]
          : grouped(records, 'id_sesi').values.toList();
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
          : (tab == 0
                ? students.length
                : _grouping == 'Per sesi'
                ? sessions.length
                : periods.length);
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          SectionHeader(
            widget.student ? 'Riwayat kehadiran' : 'Rekap kehadiran',
          ),
          if (!widget.student && classes.length == 1)
            Text(classes.single, style: const TextStyle(color: Brand.muted)),
          const SizedBox(height: 12),
          SegmentTabs(
            labels: const ['Hari ini', 'Minggu', 'Bulan', 'Semester'],
            selected: _periods.indexOf(_period),
            onChanged: (index) => _pickPeriod(_periods[index]),
          ),
          const SizedBox(height: 10),
          if (records.isNotEmpty)
            _overview(records, grouped(records, 'id_siswa').length),
          ActionTiles([
            (
              icon: Icons.tune_outlined,
              label: _active == 0 ? 'Filter' : 'Filter ($_active)',
              onTap: () => _filterSheet(options),
            ),
            if (!widget.student && records.isNotEmpty) ...[
              (
                icon: Icons.picture_as_pdf_outlined,
                label: 'Ekspor PDF',
                onTap: _exporting
                    ? null
                    : () => _export(records, 'pdf', options),
              ),
              (
                icon: Icons.table_chart_outlined,
                label: 'Ekspor Excel',
                onTap: _exporting
                    ? null
                    : () =>
                          _export(records, 'excel', options, details: !compact),
              ),
            ],
          ]),
          const SizedBox(height: 14),
          if (records.isEmpty)
            EmptyState(
              icon: Icons.inbox_outlined,
              title: widget.student
                  ? 'Belum ada riwayat kehadiran.'
                  : 'Belum ada catatan kehadiran.',
              detail: '$_range. Pilih periode lain atau ubah filter.',
            ),
          if (records.isNotEmpty) ...[
            if (widget.student) ...[
              _ReportTotals(records: records),
              const SizedBox(height: 12),
              _history(records.skip(_page * 20).take(20).toList()),
            ] else ...[
              if (compact)
                const Text(
                  'Data periode ini besar, jadi hanya ringkasan per siswa yang ditampilkan. Pilih satu kelas untuk melihat sesi dan statistik.',
                )
              else
                SegmentTabs(
                  labels: const ['Per siswa', 'Per sesi', 'Statistik'],
                  selected: tab,
                  onChanged: (index) => setState(() {
                    _tab = index;
                    _page = 0;
                  }),
                ),
              const SizedBox(height: 12),
              if (tab == 0) ...[
                TextField(
                  controller: _search,
                  decoration: const InputDecoration(
                    hintText: 'Cari nama siswa',
                    prefixIcon: Icon(Icons.search_outlined),
                  ),
                  onChanged: (_) => setState(() => _page = 0),
                ),
                const SizedBox(height: 10),
                if (students.isEmpty)
                  const Text('Nama siswa tidak ditemukan.')
                else
                  GroupCard([
                    for (final list in students.skip(_page * 20).take(20))
                      _studentRow(list, options),
                  ]),
              ],
              if (tab == 1 && widget.account.role == AppRole.admin) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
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
                const SizedBox(height: 10),
              ],
              if (tab == 1 && _grouping != 'Per sesi' && periods.isNotEmpty)
                GroupCard([
                  for (final entry in periods.entries.skip(_page * 20).take(20))
                    ListTile(
                      title: Text(_periodTitle(entry.key), style: _bold),
                      subtitle: Text(
                        '${entry.value.length} sesi · ${_breakdown(entry.value.expand((session) => session).toList())}',
                        style: _small,
                      ),
                      trailing: const Icon(Icons.chevron_right_outlined),
                      onTap: () =>
                          _periodSheet(_periodTitle(entry.key), entry.value),
                    ),
                ], indent: 16),
              if (tab == 1 && _grouping == 'Per sesi')
                ..._byDate(sessions.skip(_page * 20).take(20).toList()),
              if (tab == 2) AttendanceCharts(records: records),
            ],
            if ((widget.student || tab != 2) && shown > 20)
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
              style: TextStyle(fontSize: 12, color: Brand.muted),
            ),
          ],
        ],
      );
    },
  );
}

const _bold = TextStyle(fontWeight: FontWeight.w700);
const _small = TextStyle(fontSize: 12);

/// Jumlah per status yang tidak nol, mis. "4 hadir · 1 izin".
String _breakdown(List<RowData> data) => [
  for (final status in AttendanceStatus.values)
    if (countOf(data, {status}) > 0)
      '${countOf(data, {status})} ${status.label.toLowerCase()}',
].join(' · ');

String _reportDate(DateTime date) {
  return '${weekdays[date.weekday % 7]}, ${longDate(date)}';
}

class _ReportTotals extends StatelessWidget {
  const _ReportTotals({required this.records});
  final List<RowData> records;

  @override
  Widget build(BuildContext context) => CountTiles([
    for (final status in AttendanceStatus.values)
      (
        key: status.name,
        label: status.label,
        value: countOf(records, {status}),
        color: status.color,
      ),
  ]);
}
