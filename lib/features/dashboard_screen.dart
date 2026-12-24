import 'package:flutter/foundation.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../auth_service.dart';
import '../core/app_theme.dart';
import '../core/widgets/app_widgets.dart';
import '../core/widgets/hero_card.dart';
import 'attendance_screen.dart';
import 'gate_screen.dart';
import 'holiday_screen.dart';
import 'late_attendance_screen.dart';
import 'monitor_screen.dart';
import 'report_screen.dart';
import 'school_api.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.api,
    required this.account,
    required this.open,
  });
  final SchoolApi api;
  final Account account;
  final ValueChanged<String> open;
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<RowData> _future = _load();
  DateTime get _now => toWib();
  int? _day;
  Timer? _timer;
  String _class = '';
  int _limit = 30;
  bool _semester = false;
  bool get _teacher => widget.account.role == AppRole.guru;
  bool get _student => widget.account.role == AppRole.siswa;
  bool get _principal => widget.account.role == AppRole.kepalaSekolah;
  @override
  void initState() {
    super.initState();
    if (_student || _teacher) {
      _timer = Timer.periodic(const Duration(seconds: 20), (_) {
        if (mounted) _update();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<RowData> _load() async {
    final past = dateKey(_now.subtract(const Duration(days: 29)));
    final today = dateKey(_now);
    final result = await Future.wait([
      widget.api.call((_student || _teacher) ? 'jadwalSaya' : 'berandaData'),
      widget.api.call(
        _student || _teacher ? 'rekapAbsensi' : 'ringkasanAbsensi',
        {
          if (_teacher) 'sesi_terakhir': true,
          'dari': _teacher
              ? past
              : _student
              ? dateKey(DateTime.utc(_now.year, _now.month))
              : (_principal
                    ? (_semester
                          ? dateKey(
                              DateTime.utc(_now.year, _now.month <= 6 ? 1 : 7),
                            )
                          : past)
                    : dateKey(_now.subtract(const Duration(days: 6)))),
          'sampai': today,
        },
      ),
      if (_student || _teacher) widget.api.call('sesiSaya'),
      if (_student) widget.api.call('gerbangSaya'),
    ]);
    return {
      ...result.first,
      'records': rows(result[1]),
      'students': rows({'rows': result[1]['siswa']}),
      if (result.length >= 3) 'sessions': rows(result[2]),
      if (result.length == 4) 'gate': result[3],
    };
  }

  void _refresh() => setState(() {
    _future = _load();
  });

  /// Pembaruan berkala. Data terakhir tetap tampil jika jaringan terganggu.
  Future<void> _update() async {
    final current = _future;
    try {
      final result = await _load();
      if (mounted && identical(current, _future)) {
        setState(() {
          _future = SynchronousFuture(result);
        });
      }
    } catch (_) {}
  }

  Widget _stat(String title, String count, IconData icon, {Color? accent}) =>
      StatCard(label: title, value: count, icon: icon, accent: accent);
  Widget _grid(List<Widget> cards) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 940
          ? 4
          : box.maxWidth >= 620
          ? 3
          : 2;
      final width = (box.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final card in cards) SizedBox(width: width, child: card),
        ],
      );
    },
  );
  String _percent(num part, num total) =>
      total == 0 ? '0%' : '${(part / total * 100).round()}%';
  Future<void> _studentDetail(List<RowData> records) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(valueOf(records.first, 'siswa')),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(valueOf(records.first, 'kelas')),
          PersentaseBar(fraction: presence(records)),
          _summary(records),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => FeatureData(
    keepPrevious: true,
    future: _future,
    onRetry: _refresh,
    builder: (data) {
      final records = (data['records'] as List).cast<RowData>();
      final today = records
          .where((row) => dateKey(toWib(row['tanggal'])) == dateKey(_now))
          .toList();
      final sessions = (data['sessions'] as List? ?? []).cast<RowData>();
      final active = sessions.where(
        (row) =>
            row['status_sesi'] == 'aktif' &&
            (row['jam_ditutup'] as num) > DateTime.now().millisecondsSinceEpoch,
      );
      // Admin dan kepala sekolah menerima ringkasan tanpa waktu per siswa.
      final detailed = _student || _teacher;
      final recent = detailed ? _recent(records) : <RowData>[];
      final todayRecord = detailed ? _recent(today).firstOrNull : null;
      final studentStatus =
          parseStatus(todayRecord?['status_absensi'])?.label ?? 'Belum absen';
      final studentClass = valueOf(
        todayRecord ?? recent.firstOrNull ?? {},
        'kelas',
      );
      final latestSession = recent.isEmpty ? <RowData>[] : _last(records);
      final totals = data['totals'] as List?;
      final students = _principal
          ? grouped(
              (data['students'] as List<RowData>)
                  .where((row) => _class.isEmpty || row['kelas'] == _class)
                  .toList(),
              'id_siswa',
            ).values.toList()
          : <List<RowData>>[];
      final num present = _teacher
          ? latestSession.where((row) {
              final status = parseStatus(row['status_absensi']);
              return status == AttendanceStatus.hadir ||
                  status == AttendanceStatus.terlambat;
            }).length
          : totals?[5] as num? ?? 0;
      final num total = _teacher
          ? latestSession.length
          : totals?[4] as num? ?? 0;
      final wide = kIsWeb && MediaQuery.sizeOf(context).width >= 800;
      final gate = _student ? data['gate'] as RowData : null;
      final missed = (data['terlewat'] as List? ?? []).length;
      final subtitle = _student
          ? (studentClass.isEmpty ? 'Siswa' : 'Siswa · $studentClass')
          : _teacher
          ? (missed > 0
                ? '$missed pelajaran belum diabsen.'
                : 'Semua pelajaran sudah diabsen.')
          : lessonSummary(data['pelajaran']) ?? widget.account.role.label;
      final hero = _student
          ? HeroCard(
              label: 'Status kehadiran hari ini',
              note: longDate(_now),
              title: studentStatus,
              statsCaption: 'Pelajaran bulan ini',
              stats: [
                ('Hadir', '${countOf(records, {AttendanceStatus.hadir})}'),
                (
                  'Terlambat',
                  '${countOf(records, {AttendanceStatus.terlambat})}',
                ),
                (
                  'Izin/Sakit',
                  '${countOf(records, {AttendanceStatus.izin, AttendanceStatus.sakit})}',
                ),
                ('Alpa', '${countOf(records, {AttendanceStatus.alpa})}'),
              ],
              secondary: (
                label: 'Riwayat',
                icon: null,
                onTap: () => widget.open('riwayat'),
              ),
              primary: (
                label: 'Pindai QR',
                icon: Icons.qr_code_scanner,
                onTap: () => widget.open('scan-qr'),
              ),
            )
          : _teacher
          ? HeroCard(
              label: 'Kehadiran sesi terakhir',
              note: total == 0
                  ? 'Belum ada catatan'
                  : valueOf(latestSession.first, 'kelas'),
              title: total == 0 ? '—' : '$present / $total',
              progress: total == 0 ? null : present / total,
              stats: [
                (
                  'Hadir',
                  '${countOf(latestSession, {AttendanceStatus.hadir})}',
                ),
                (
                  'Terlambat',
                  '${countOf(latestSession, {AttendanceStatus.terlambat})}',
                ),
                (
                  'Izin/Sakit',
                  '${countOf(latestSession, {AttendanceStatus.izin, AttendanceStatus.sakit})}',
                ),
                ('Alpa', '${countOf(latestSession, {AttendanceStatus.alpa})}'),
              ],
              secondary: (
                label: 'Rekap',
                icon: null,
                onTap: () => widget.open('rekap'),
              ),
              primary: (
                label: 'Buat QR',
                icon: Icons.qr_code_2,
                onTap: () => widget.open('buat-qr'),
              ),
            )
          : _principal
          ? HeroCard(
              label: 'Kehadiran hari ini',
              note: longDate(_now),
              title: total == 0 ? '—' : _percent(present, total),
              progress: total == 0 ? null : present / total,
              stats: [
                ('Hadir', '$present'),
                ('Catatan', '$total'),
                ('Alpa', '${totals![6]}'),
              ],
              secondary: (
                label: 'Gerbang',
                icon: null,
                onTap: () => widget.open('gerbang'),
              ),
              primary: (
                label: 'Lihat rekap',
                icon: Icons.bar_chart,
                onTap: () => widget.open('rekap'),
              ),
            )
          : HeroCard(
              label: 'Data sekolah',
              note: longDate(_now),
              title: '${totals![0]} siswa',
              stats: [
                ('Guru', '${totals[1]}'),
                ('Kelas', '${totals[2]}'),
                ('Sesi aktif', '${totals[3]}'),
              ],
              secondary: (
                label: 'Kelola data',
                icon: null,
                onTap: () => widget.open('data-master'),
              ),
              primary: (
                label: 'QR gerbang',
                icon: Icons.qr_code_2,
                onTap: () => widget.open('gerbang'),
              ),
            );
      final menu = <MenuEntry>[
        if (_teacher && missed > 0)
          (
            icon: Icons.assignment_late_outlined,
            title: 'Absensi terlewat',
            detail: '$missed pelajaran belum diabsen. Isi susulan.',
            color: const Color(0xFFB3401F),
            onTap: () => _push(MissedLessonsScreen(api: widget.api)),
          ),
        if (_teacher &&
            valueOf(widget.account.data, 'wali_kelas_id_kelas').isNotEmpty)
          (
            icon: Icons.sensor_door_outlined,
            title: 'Gerbang kelas wali',
            detail: 'Jam datang dan pulang siswa Anda',
            color: const Color(0xFF17714A),
            onTap: () => _push(
              Scaffold(
                appBar: AppBar(title: const Text('Gerbang kelas wali')),
                body: GateScreen(api: widget.api, admin: false),
              ),
            ),
          ),
        if (!_teacher && !_student) ...[
          (
            icon: Icons.fact_check_outlined,
            title: 'Pantau pelajaran',
            detail: 'Cek kelas yang belum diabsen',
            color: Brand.blue,
            onTap: _monitor,
          ),
          (
            icon: Icons.sensor_door_outlined,
            title: 'Absensi gerbang',
            detail:
                gateSummary(data['gerbang']) ?? 'Lihat datang dan pulang siswa',
            color: const Color(0xFF17714A),
            onTap: () => widget.open('gerbang'),
          ),
        ],
        if (!_teacher && !_student && !_principal) ...[
          (
            icon: Icons.people_outline,
            title: 'Kelola data siswa',
            detail: 'Cari, ubah, atau impor data siswa',
            color: const Color(0xFF6B3FB0),
            onTap: () => widget.open('data-master/siswa'),
          ),
          (
            icon: Icons.bar_chart,
            title: 'Lihat rekap absensi',
            detail: 'Periksa catatan kehadiran kelas',
            color: const Color(0xFF9A5B00),
            onTap: () => widget.open('rekap'),
          ),
        ],
      ];
      final shortcuts = <Widget>[
        if (menu.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.only(top: 18, bottom: 10),
            child: Text('Menu', style: _sectionStyle),
          ),
          MenuGrid(menu),
        ],
      ];
      return ListView(
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          _Header(
            wide: wide,
            name: widget.account.name,
            subtitle: subtitle,
            onSearch: _student || _teacher || _principal
                ? null
                : (term) => widget.open(
                    'data-master/siswa?cari=${Uri.encodeQueryComponent(term)}',
                  ),
            child: wide ? null : hero,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (data['libur'] case final String holiday) ...[
                  const SizedBox(height: 12),
                  HolidayNotice(holiday),
                ],
                if (wide) ...[
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: hero),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: shortcuts,
                        ),
                      ),
                    ],
                  ),
                ] else
                  ...shortcuts,
                if (_principal && today.isNotEmpty) _summary(today),
                if (_student) ...[
                  const SizedBox(height: 12),
                  GateStudentCard(
                    data: gate!,
                    onScan: () => widget.open('scan-qr'),
                  ),
                  const SizedBox(height: 16),
                  const Text('Jadwal hari ini', style: _sectionStyle),
                  const SizedBox(height: 8),
                  ..._schedule(rows(data), sessions, dayOverride: _now),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Flexible(
                        child: Text('Riwayat absensi', style: _sectionStyle),
                      ),
                      TextButton(
                        onPressed: () => widget.open('riwayat'),
                        child: const Text('Lihat semua'),
                      ),
                    ],
                  ),
                  if (recent.isEmpty)
                    const Text('Belum ada catatan kehadiran.'),
                  for (final row in recent.take(3))
                    Card(
                      child: ListTile(
                        title: Text(
                          _displayDate(toWib(row['tanggal'])),
                          style: _rowStyle,
                        ),
                        subtitle: Text(
                          [
                            valueOf(row, 'kelas'),
                            valueOf(row, 'mapel'),
                          ].where((label) => label.isNotEmpty).join(' \u00b7 '),
                        ),
                        trailing: _DashboardStatus(
                          status:
                              parseStatus(row['status_absensi']) ??
                              AttendanceStatus.alpa,
                        ),
                        onTap: () => widget.open('riwayat'),
                      ),
                    ),
                ],
                if (_teacher && latestSession.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Flexible(
                        child: Text('Daftar siswa', style: _sectionStyle),
                      ),
                      TextButton(
                        onPressed: () => widget.open('rekap'),
                        child: const Text('Lihat semua'),
                      ),
                    ],
                  ),
                  for (final row in latestSession.take(3))
                    Card(
                      child: ListTile(
                        leading: AvatarInisial(
                          valueOf(row, 'siswa'),
                          radius: 16,
                        ),
                        title: Text(valueOf(row, 'siswa'), style: _rowStyle),
                        trailing: _DashboardStatus(
                          status:
                              parseStatus(row['status_absensi']) ??
                              AttendanceStatus.alpa,
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 18),
                if (_student && active.isNotEmpty) ...[
                  const SectionHeader('Absen sekarang'),
                  for (final row in active)
                    Card(
                      child: ListTile(
                        title: Text(valueOf(row, 'mapel')),
                        subtitle: Text(
                          '${row['guru']} · Berakhir ${clockWib(row['jam_ditutup'])}',
                        ),
                        trailing: TextButton(
                          onPressed: () => widget.open('scan-qr'),
                          child: const Text('Pindai QR'),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                ],
                ExpansionTile(
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    _student || _teacher
                        ? 'Jadwal dan kehadiran'
                        : 'Detail kehadiran',
                    style: _sectionStyle,
                  ),
                  children: [
                    if (_student || _teacher) ...[
                      SectionHeader(
                        _day == null ? 'Jadwal hari ini' : 'Jadwal mingguan',
                      ),
                      if (_student)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => setState(
                              () => _day = _day == null
                                  ? (_now.weekday.clamp(1, 6))
                                  : null,
                            ),
                            child: Text(
                              _day == null
                                  ? 'Lihat jadwal mingguan'
                                  : 'Kembali ke jadwal hari ini',
                            ),
                          ),
                        ),
                      if (_day != null)
                        Wrap(
                          spacing: 6,
                          children: [
                            for (var day = 1; day <= 6; day++)
                              ChoiceChip(
                                label: Text(weekdays[day]),
                                selected: _day == day,
                                onSelected: (_) => setState(() => _day = day),
                              ),
                          ],
                        ),
                      ..._schedule(rows(data), sessions),
                      const SizedBox(height: 20),
                      if (_student) ...[
                        const SectionHeader('Kehadiran bulan ini'),
                        if (records.isEmpty)
                          const Text('Belum ada catatan kehadiran.')
                        else ...[
                          PersentaseBar(fraction: presence(records)),
                          _summary(records),
                        ],
                      ],
                      if (_teacher &&
                          valueOf(
                            widget.account.data,
                            'wali_kelas_id_kelas',
                          ).isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => widget.open('rekap'),
                            child: const Text('Rekap kelas wali'),
                          ),
                        ),
                    ] else ...[
                      _grid([
                        if (!_principal) ...[
                          _stat(
                            'Total guru',
                            '${(data['totals'] as List)[1]}',
                            Icons.people_outline,
                          ),
                          for (final state in AttendanceStatus.values)
                            _stat(
                              state.label,
                              '${countOf(today, {state})}',
                              state.icon,
                              accent: state.color,
                            ),
                          _stat(
                            'Total kelas',
                            '${(data['totals'] as List)[2]}',
                            Icons.meeting_room_outlined,
                          ),
                        ],
                        _stat(
                          'Sesi aktif',
                          '${(data['totals'] as List)[3]}',
                          Icons.qr_code,
                        ),
                        _stat(
                          'Kehadiran hari ini',
                          _percent(
                            (data['totals'] as List)[5] as num,
                            (data['totals'] as List)[4] as num,
                          ),
                          Icons.bar_chart,
                        ),
                        if (_principal) ...[
                          _stat(
                            'Kehadiran bulan ini',
                            _percent(
                              (data['totals'] as List)[8] as num,
                              (data['totals'] as List)[7] as num,
                            ),
                            Icons.calendar_month,
                          ),
                          _stat(
                            'Alpa hari ini',
                            '${(data['totals'] as List)[6]}',
                            Icons.warning_amber,
                          ),
                        ],
                      ]),
                      const SizedBox(height: 20),
                      if (!_principal) ...[
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton(
                              onPressed: () =>
                                  widget.open('data-master/jadwal'),
                              child: const Text('Susun jadwal'),
                            ),
                          ],
                        ),
                        const SectionHeader('Sesi berjalan'),
                        if (active.isEmpty)
                          const Text('Belum ada sesi berjalan.'),
                        for (final session in active)
                          Card(
                            child: ListTile(
                              title: Text(
                                '${session['kelas']} · ${session['mapel']}',
                              ),
                              subtitle: Text(valueOf(session, 'guru')),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => Scaffold(
                                    appBar: AppBar(
                                      title: const Text('Detail sesi'),
                                    ),
                                    body: SessionScreen(
                                      api: widget.api,
                                      id: valueOf(session, 'id'),
                                      role: widget.account.role,
                                      uid: widget.account.uid,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 20),
                      ],
                      if (_principal)
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('30 hari'),
                              selected: !_semester,
                              onSelected: (_) {
                                _semester = false;
                                _refresh();
                              },
                            ),
                            ChoiceChip(
                              label: const Text('Semester'),
                              selected: _semester,
                              onSelected: (_) {
                                _semester = true;
                                _refresh();
                              },
                            ),
                          ],
                        ),
                      AttendanceCharts(records: records),
                      if (_principal && records.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        const SectionHeader('Kelompok tingkat kehadiran'),
                        DropdownButtonFormField<String>(
                          initialValue: _class,
                          decoration: const InputDecoration(labelText: 'Kelas'),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('Semua kelas'),
                            ),
                            for (final name in grouped(records, 'kelas').keys)
                              DropdownMenuItem(value: name, child: Text(name)),
                          ],
                          onChanged: (value) => setState(() {
                            _class = value ?? '';
                            _limit = 30;
                          }),
                        ),
                        for (final entry in students.take(_limit))
                          Card(
                            child: ListTile(
                              title: Text(valueOf(entry.first, 'siswa')),
                              subtitle: Text(
                                '${entry.first['kelas']} · ${group(presence(entry))}',
                              ),
                              trailing: Text(
                                '${(presence(entry) * 100).round()}%',
                              ),
                              onTap: () => _studentDetail(entry),
                            ),
                          ),
                        if (students.length > _limit)
                          TextButton(
                            onPressed: () => setState(() => _limit += 30),
                            child: Text(
                              'Tampilkan ${students.length - _limit} siswa lagi',
                            ),
                          ),
                      ],
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
  List<RowData> _recent(List<RowData> data) => [...data]
    ..sort((a, b) => (b['jam_absen'] as num).compareTo(a['jam_absen'] as num));
  List<RowData> _last(List<RowData> data) {
    final last = _recent(data).first['id_sesi'];
    return data.where((row) => row['id_sesi'] == last).toList();
  }

  Future<void> _push(Widget screen) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (context) => screen),
    );
    if (mounted) _refresh();
  }

  void _monitor() => _push(
    MonitorScreen(api: widget.api, admin: widget.account.role == AppRole.admin),
  );

  Widget _summary(List<RowData> records) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final status in AttendanceStatus.values)
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFFF5F8FF),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${countOf(records, {status})} ',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    TextSpan(text: status.label),
                  ],
                ),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
      ],
    ),
  );
  List<Widget> _schedule(
    List<RowData> all,
    List<RowData> sessions, {
    DateTime? dayOverride,
  }) {
    final now = _now;
    final selectedDate =
        dayOverride ??
        (_day == null ? now : now.add(Duration(days: _day! - now.weekday)));
    final today =
        all.where((row) => scheduleOccursOn(row, selectedDate)).toList()..sort(
          (a, b) => valueOf(a, 'jam_mulai').compareTo(valueOf(b, 'jam_mulai')),
        );
    final current =
        '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';
    if (today.isEmpty) {
      return [
        Text(
          _teacher
              ? 'Tidak ada jadwal mengajar hari ini.'
              : 'Tidak ada jadwal pelajaran.',
        ),
      ];
    }
    return [
      for (final row in today)
        Builder(
          builder: (context) {
            final session = sessions
                .where((item) => item['id_jadwal'] == row['id'])
                .firstOrNull;
            final started =
                dateKey(selectedDate) == dateKey(now) &&
                valueOf(row, 'jam_mulai').compareTo(current) <= 0 &&
                valueOf(row, 'jam_selesai').compareTo(current) > 0;
            final state = session == null
                ? 'Belum dibuka'
                : session['status_sesi'] == 'aktif'
                ? 'Aktif'
                : 'Selesai';
            return Card(
              color: started
                  ? Theme.of(context).colorScheme.primaryContainer
                  : null,
              child: ListTile(
                title: Text(
                  '${row['jam_mulai']}–${row['jam_selesai']} · ${row['mapel']}',
                ),
                subtitle: Text(
                  _teacher ? '${row['kelas']} · $state' : valueOf(row, 'guru'),
                ),
                trailing: _teacher && started && state != 'Selesai'
                    ? TextButton(
                        onPressed: () => widget.open('buat-qr'),
                        child: Text(
                          state == 'Aktif'
                              ? 'Lanjutkan sesi'
                              : 'Buat QR absensi',
                        ),
                      )
                    : null,
              ),
            );
          },
        ),
    ];
  }
}

const _sectionStyle = TextStyle(fontSize: 16, fontWeight: FontWeight.w800);
const _rowStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w700);

String _displayDate(DateTime date) {
  return '${weekdays[date.weekday % 7]}, ${longDate(date)}';
}

class _DashboardStatus extends StatelessWidget {
  const _DashboardStatus({required this.status});
  final AttendanceStatus status;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      color: Color.alphaBlend(
        status.color.withValues(alpha: .12),
        Colors.white,
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Color.alphaBlend(const Color(0x88000000), status.color),
        ),
      ),
    ),
  );
}

/// Kepala beranda: latar biru yang memudar, sapaan, pencarian, dan kartu utama.
class _Header extends StatelessWidget {
  const _Header({
    required this.wide,
    required this.name,
    required this.subtitle,
    this.onSearch,
    this.child,
  });
  final bool wide;
  final String name;
  final String subtitle;
  final ValueChanged<String>? onSearch;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    margin: wide ? const EdgeInsets.fromLTRB(16, 16, 16, 0) : null,
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    decoration: BoxDecoration(
      borderRadius: wide ? BorderRadius.circular(28) : null,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: wide
            ? const [Brand.blue, Brand.blueMid]
            : const [Brand.blue, Brand.blueMid, Brand.page],
        stops: wide ? null : const [0, .5, 1],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(
                text: 'Halo, ',
                style: TextStyle(color: Color(0xFFD6DFFB)),
              ),
              TextSpan(text: name),
            ],
          ),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 30,
            height: 1.2,
            fontWeight: FontWeight.w800,
            letterSpacing: -.8,
          ),
        ),
        const SizedBox(height: 4),
        Text(subtitle, style: const TextStyle(color: Colors.white)),
        const SizedBox(height: 16),
        if (onSearch != null) ...[
          TextField(
            textInputAction: TextInputAction.search,
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) onSearch!(value.trim());
            },
            decoration: const InputDecoration(
              hintText: 'Cari nama atau NISN siswa',
              prefixIcon: Icon(Icons.search),
              border: _searchBorder,
              enabledBorder: _searchBorder,
            ),
          ),
          const SizedBox(height: 14),
        ],
        ?child,
      ],
    ),
  );
}

const _searchBorder = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(32)),
  borderSide: BorderSide.none,
);
