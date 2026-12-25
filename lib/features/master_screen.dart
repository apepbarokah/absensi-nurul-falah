import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/app_theme.dart';
import '../core/widgets/app_widgets.dart';
import '../core/widgets/segment_tabs.dart';
import '../core/widgets/tiles.dart';
import '../core/widgets/motion.dart';
import '../core/widgets/responsive_data.dart';
import 'account_batch_screen.dart';
import 'school_api.dart';
import 'picked_file.dart';
import 'import_table.dart';
import 'promotion_screen.dart';
import 'schedule_import.dart';
import 'student_import.dart';
import 'teacher_import.dart';

const schemas = {
  'siswa': [
    'nisn',
    'nama_siswa',
    'id_kelas',
    'jenis_kelamin',
    'nis',
    'alamat',
    'nama_ortu',
    'no_hp_ortu',
  ],
  'guru': [
    'nip',
    'nama_guru',
    'no_hp',
    'wali_kelas_id_kelas',
    'id_mapel_1',
    'id_mapel_2',
  ],
  'kelas': ['nama_kelas', 'jurusan', 'tingkat'],
  'mata_pelajaran': ['nama_mapel'],
  'jadwal': [
    'tanggal_jadwal',
    'hari',
    'jam_mulai',
    'jam_selesai',
    'id_kelas',
    'id_mapel',
    'id_guru',
  ],
  'users': ['username', 'nama', 'role', 'status'],
};
const labels = {
  'nisn': 'NISN',
  'nis': 'NIS',
  'nip': 'NIP',
  'id_kelas': 'Kelas',
  'id_guru': 'Guru',
  'id_mapel': 'Mata pelajaran',
  'id_mapel_1': 'Mata pelajaran utama',
  'id_mapel_2': 'Mata pelajaran kedua',
  'tanggal_jadwal': 'Tanggal jadwal',
  'nama_mapel': 'Nama mata pelajaran',
  'jam_mulai': 'Jam mulai (HH:mm)',
  'jam_selesai': 'Jam selesai (HH:mm)',
  'wali_kelas_id_kelas': 'Wali kelas',
  'role': 'Peran',
  'password': 'Kata sandi awal',
  'nama_ortu': 'Nama orang tua',
  'no_hp_ortu': 'No. HP orang tua',
  'no_hp': 'No. HP',
  'jenis_kelamin': 'Jenis kelamin',
  'status_akun': 'Status akun',
};
const genders = {'L': 'Laki-laki', 'P': 'Perempuan'};
const relations = {
  'id_kelas': 'kelas',
  'id_guru': 'guru',
  'id_mapel': 'mata_pelajaran',
  'id_mapel_1': 'mata_pelajaran',
  'id_mapel_2': 'mata_pelajaran',
  'wali_kelas_id_kelas': 'kelas',
};
const names = {
  'kelas': 'nama_kelas',
  'guru': 'nama_guru',
  'siswa': 'nama_siswa',
  'mata_pelajaran': 'nama_mapel',
};
const roles = {
  'siswa': 'Siswa',
  'guru': 'Guru',
  'admin': 'Admin',
  'kepala_sekolah': 'Kepala Sekolah',
};
const studentStates = {
  'aktif': 'Aktif',
  'lulus': 'Lulus',
  'keluar': 'Pindah/keluar',
};
const optional = {
  'tanggal_jadwal',
  'id_mapel_2',
  'nis',
  'alamat',
  'nama_ortu',
  'no_hp_ortu',
  'no_hp',
  'wali_kelas_id_kelas',
};
String labelOf(String key) =>
    labels[key] ??
    '${key[0].toUpperCase()}${key.substring(1).replaceAll('_', ' ')}';

class MasterScreen extends StatefulWidget {
  const MasterScreen({
    super.key,
    required this.api,
    required this.kind,
    this.initialQuery = '',
    this.onSwitch,
  });
  final SchoolApi api;
  final String kind;
  final String initialQuery;

  /// Berpindah ke jenis data lain tanpa kembali ke menu.
  final ValueChanged<String>? onSwitch;
  @override
  State<MasterScreen> createState() => _MasterScreenState();
}

class _MasterScreenState extends State<MasterScreen> {
  Future<void> _template() async {
    if (kind == 'guru') {
      return _share(createTeacherTemplate(_importNames), 'template-guru.xlsx');
    }
    final book = Excel.createExcel();
    book['Sheet1'].appendRow(schemas['siswa']!.map(TextCellValue.new).toList());
    final classes = book['Referensi kelas'];
    classes.appendRow([TextCellValue('id_kelas'), TextCellValue('Nama kelas')]);
    for (final classroom in (_catalogs['kelas'] ?? {}).entries) {
      classes.appendRow([
        TextCellValue(classroom.key),
        TextCellValue(classroom.value),
      ]);
    }
    final bytes = book.encode();
    if (bytes == null) return;
    await _share(Uint8List.fromList(bytes), 'template-siswa.xlsx');
  }

  ImportNames get _importNames => {
    'kelas': _catalogs['kelas'] ?? {},
    'mapel': _catalogs['mata_pelajaran'] ?? {},
    if (kind == 'jadwal') 'guru': _catalogs['guru'] ?? {},
  };

  /// Jadwal sesuai filter kelas. Berkasnya dapat diubah lalu diimpor lagi.
  Future<void> _downloadSchedules() async {
    if (_changing) return;
    setState(() => _changing = true);
    try {
      final all = <RowData>[];
      String? cursor;
      do {
        final page = await widget.api.call('dataMaster', {
          'jenis': 'jadwal',
          'kelas': _class,
          'cursor': cursor,
          'ukuran': '500',
        });
        all.addAll(rows(page));
        cursor = page['next'] as String?;
      } while (cursor != null);
      if (!mounted) return;
      await _share(createScheduleExcel(all, _importNames), 'jadwal.xlsx');
    } catch (error) {
      if (mounted) {
        showAppSnackbar(
          context,
          error is SchoolError ? apiError(error) : 'Ekspor gagal. Coba lagi.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  Future<void> _share(Uint8List bytes, String name) async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            name: name,
            mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        fileNameOverrides: [name],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _import() async {
    if (_changing) return;
    setState(() => _changing = true);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
      final file = files.firstOrNull;
      if (file == null || !mounted) return;
      final bytes = await readPickedFile(file, 1024 * 1024);
      if (!mounted) return;
      final tables = Excel.decodeBytes(bytes).tables;
      final lines = sheetLines(
        tables[{'jadwal': 'Jadwal', 'guru': 'Guru'}[kind]] ??
            tables.values.firstOrNull,
      );
      final (action, entries) = switch (kind) {
        'jadwal' => ('imporJadwal', scheduleEntries(lines, _importNames)),
        'guru' => ('imporGuru', teacherEntries(lines, _importNames)),
        _ => (
          'imporSiswa',
          studentEntries(
            lines,
            schemas['siswa']!,
            optional,
            _catalogs['kelas'] ?? {},
          ),
        ),
      };
      final confirmed = await confirmAction(
        context,
        title: 'Impor $kind?',
        message:
            '${entries.length} $kind baru akan ditambahkan. Bila ada satu baris yang salah, tidak ada yang disimpan.',
        action: 'Impor',
      );
      if (!confirmed || !mounted) return;
      final result = await widget.api.call(action, {'rows': entries});
      if (mounted) {
        _first();
        showAppSnackbar(context, '${result['jumlah']} $kind berhasil diimpor.');
      }
    } catch (error) {
      if (mounted) {
        showAppSnackbar(
          context,
          error is FormatException ? error.message : apiError(error),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  late final _search = TextEditingController(text: widget.initialQuery);
  final _pages = <String>[];
  late String _query = widget.initialQuery;
  String _class = '';
  String _state = 'aktif';
  late bool _grid = widget.kind == 'jadwal';
  int? _gridDay;
  bool _changing = false;
  int? _column;
  bool _ascending = true;
  Map<String, Map<String, String>> _catalogs = {};
  String get kind => widget.kind;
  late Future<RowData> _data = _load();
  Future<RowData> _load() async {
    final kinds = {
      for (final field in schemas[kind]!)
        if (relations[field] != null) relations[field]!,
    };
    if (kind == 'users') kinds.addAll(['guru', 'siswa']);
    _catalogs = Map.fromEntries(
      await Future.wait(
        kinds.map((entity) async {
          final options = <String, String>{};
          String? cursor;
          do {
            final data = await widget.api.call('dataMaster', {
              'jenis': entity,
              'cursor': cursor,
              'ukuran': '500',
            });
            final page = rows(data);
            for (final row in page) {
              if (kind != 'users' || valueOf(row, 'uid').isEmpty) {
                options[valueOf(row, 'id')] = valueOf(row, names[entity]!);
              }
            }
            cursor = data['next'] as String?;
          } while (cursor != null);
          return MapEntry(entity, options);
        }),
      ),
    );
    return widget.api.call('dataMaster', {
      'jenis': kind,
      'cari': _query,
      'kelas': _class,
      if (kind == 'siswa') 'status_siswa': _state,
      'cursor': _pages.lastOrNull,
      // Tampilan per hari memerlukan semua jadwal sekaligus.
      if (kind == 'jadwal' && _grid) 'ukuran': '500',
    });
  }

  void _reload() => setState(() {
    _data = _load();
  });
  void _first() {
    _pages.clear();
    _reload();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _value(RowData row, String key) {
    final value = valueOf(row, key);
    if (key == 'hari') return weekdays[int.tryParse(value)?.clamp(0, 6) ?? 0];
    if (key == 'role') return roles[value] ?? value;
    if (key == 'jenis_kelamin') return genders[value] ?? value;
    if ((key == 'status' || key == 'status_akun') && value.isNotEmpty) {
      return value[0].toUpperCase() + value.substring(1);
    }
    return _catalogs[relations[key]]?[value] ?? (value.isEmpty ? '—' : value);
  }

  Future<void> _form([RowData? row]) async {
    final result = await showDialog<RowData>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          _EditForm(api: widget.api, kind: kind, catalogs: _catalogs, row: row),
    );
    if (mounted && result != null) await _done(result);
  }

  Future<void> _done(RowData result) async {
    _first();
    if (result['password'] case final String password) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Kata sandi sementara'),
          content: SelectableText(password),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: password));
              },
              child: const Text('Salin'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Selesai'),
            ),
          ],
        ),
      );
    } else {
      showAppSnackbar(context, 'Perubahan berhasil disimpan.');
    }
  }

  Future<void> _mutate(RowData row, String action) async {
    if (_changing) return;
    final name = switch (action) {
      'reset' => 'Reset kata sandi',
      'aktif' => 'Aktifkan',
      'nonaktif' => 'Nonaktifkan',
      _ => 'Hapus',
    };
    setState(() => _changing = true);
    try {
      final yes = await confirmAction(
        context,
        title: '$name data ini?',
        message: action == 'hapus' && kind == 'jadwal'
            ? 'Riwayat absensi dari jadwal ini tetap tersimpan.'
            : action == 'hapus'
            ? 'Data yang masih dipakai akan dipertahankan.'
            : 'Perubahan memengaruhi akses akun ini.',
        action: name,
      );
      if (!yes || !mounted) return;
      final result = await widget.api.call(
        kind == 'users' ? 'kelolaAkun' : 'hapusMaster',
        {'jenis': kind, 'id': row['id'], 'aksi': action},
      );
      if (mounted) await _done(result);
    } catch (error) {
      if (mounted) showAppSnackbar(context, apiError(error), error: true);
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  Future<void> _setState(RowData row, String state) async {
    if (_changing) return;
    setState(() => _changing = true);
    try {
      final name = valueOf(row, 'nama_siswa');
      final yes = await confirmAction(
        context,
        title: state == 'aktif'
            ? 'Aktifkan $name?'
            : 'Tandai $name ${studentStates[state]!.toLowerCase()}?',
        message: state == 'aktif'
            ? 'Siswa kembali ikut absensi di kelas ${_value(row, 'id_kelas')}.'
            : 'Siswa tidak lagi muncul di absensi baru. Riwayatnya tetap tersimpan dan status dapat dikembalikan.',
        action: state == 'aktif' ? 'Aktifkan' : 'Tandai',
      );
      if (!yes || !mounted) return;
      final result = await widget.api.call('statusSiswa', {
        'id': row['id'],
        'status': state,
      });
      if (mounted) await _done(result);
    } catch (error) {
      if (mounted) showAppSnackbar(context, apiError(error), error: true);
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  Future<void> _createAccounts() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) => AccountBatchScreen(api: widget.api),
      ),
    );
    if (mounted) _first();
  }

  /// Pergantian semester. Jumlah yang disetujui harus sama saat dihapus.
  Future<void> _clearSchedules() async {
    if (_changing) return;
    setState(() => _changing = true);
    try {
      final scope = {if (_class.isNotEmpty) 'kelas': _class};
      final checked = await widget.api.call('kosongkanJadwal', scope);
      if (!mounted) return;
      final total = (checked['jumlah'] as num).toInt();
      final room = _class.isEmpty
          ? 'semua kelas'
          : 'kelas ${_catalogs['kelas']?[_class] ?? ''}';
      if (total == 0) {
        showAppSnackbar(context, 'Belum ada jadwal untuk $room.');
        return;
      }
      final yes = await confirmAction(
        context,
        title: 'Hapus $total jadwal $room?',
        message: 'Biasanya dilakukan saat ganti semester. Riwayat absensi dan rekap tetap tersimpan, tetapi jadwal yang dihapus tidak dapat dikembalikan. Unduh Excel dulu jika masih diperlukan.',
        action: 'Hapus $total jadwal',
      );
      if (!yes || !mounted) return;
      final result = await widget.api.call('kosongkanJadwal', {
        ...scope,
        'jumlah': total,
      });
      if (!mounted) return;
      _first();
      showAppSnackbar(context, '${result['jumlah']} jadwal dihapus.');
    } catch (error) {
      if (mounted) showAppSnackbar(context, apiError(error), error: true);
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  Future<void> _promote() async {
    final done = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => PromotionScreen(api: widget.api)),
    );
    if (mounted && done == true) _first();
  }

  Future<void> _detail(RowData row) async {
    final future = widget.api.call('rekapAbsensi', {'siswa': row['id']});
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(valueOf(row, 'nama_siswa')),
        scrollable: true,
        content: FutureBuilder<RowData>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.hasError) return Text(apiError(snapshot.error!));
            if (!snapshot.hasData) return const LinearProgressIndicator();
            final history = rows(snapshot.data!);
            if (history.isEmpty) {
              return const Text('Belum ada catatan dalam 30 hari terakhir.');
            }
            return Wrap(
              spacing: 8,
              children: [
                for (final state in AttendanceStatus.values)
                  Chip(
                    label: Text(
                      '${state.label} ${history.where((row) => row['status_absensi'] == state.name).length}',
                    ),
                  ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  /// Kisi mingguan: satu baris pilihan hari, lalu jadwal hari terpilih.
  List<Widget> _week(List<RowData> data) {
    int count(int day) =>
        data.where((row) => valueOf(row, 'hari') == '$day').length;
    final day =
        _gridDay ??
        [
          1,
          2,
          3,
          4,
          5,
          6,
          0,
        ].firstWhere((day) => count(day) > 0, orElse: () => 1);
    final lessons = data.where((row) => valueOf(row, 'hari') == '$day').toList()
      ..sort(
        (a, b) => valueOf(a, 'jam_mulai').compareTo(valueOf(b, 'jam_mulai')),
      );
    return [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          // Minggu hanya muncul bila ada jadwalnya.
          for (final other in [1, 2, 3, 4, 5, 6, if (count(0) > 0) 0])
            ChoiceChip(
              label: Text('${weekdays[other]} ${count(other)}'),
              selected: day == other,
              onSelected: (_) => setState(() => _gridDay = other),
            ),
        ],
      ),
      const SizedBox(height: 12),
      FadeSlideIn(
        key: ValueKey(day),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (lessons.isEmpty) const Text('Tidak ada jadwal pada hari ini.'),
            if (lessons.isNotEmpty)
              GroupCard([
                for (final row in lessons)
                  ListTile(
                    leading: SizedBox(
                      width: 44,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              valueOf(row, 'jam_mulai'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              valueOf(row, 'jam_selesai'),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Brand.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    title: Text(_value(row, 'id_mapel'), style: _titleStyle),
                    subtitle: Text(
                      [
                        _value(row, 'id_kelas'),
                        _value(row, 'id_guru'),
                        if (valueOf(row, 'tanggal_jadwal').isNotEmpty)
                          valueOf(
                            row,
                            'tanggal_jadwal',
                          ).split('-').reversed.join('/'),
                      ].join(' · '),
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: _actions(row),
                    onTap: _changing ? null : () => _form(row),
                  ),
              ]),
          ],
        ),
      ),
    ];
  }

  static const _titleStyle = TextStyle(fontWeight: FontWeight.w700);

  String _title(RowData row) => _value(row, switch (kind) {
    'jadwal' => 'id_mapel',
    'users' => 'nama',
    _ => names[kind]!,
  });

  /// Keterangan singkat di bawah nama. Isian kosong tidak ditampilkan.
  String _summary(RowData row) {
    String labelled(String label, String key) =>
        valueOf(row, key).isEmpty ? '' : '$label ${_value(row, key)}';
    String plain(String key) =>
        valueOf(row, key).isEmpty ? '' : _value(row, key);
    final account = valueOf(row, 'status_akun');
    return [
      ...switch (kind) {
        'siswa' => [
          plain('id_kelas'),
          labelled('NISN', 'nisn'),
          if (account.isNotEmpty && account.toLowerCase() != 'aktif')
            'Akun ${account.toLowerCase()}',
        ],
        'guru' => [
          plain('id_mapel_1'),
          labelled('NIP', 'nip'),
          labelled('Wali', 'wali_kelas_id_kelas'),
        ],
        'kelas' => [
          labelled('Tingkat', 'tingkat'),
          plain('jurusan'),
          labelled('Wali:', 'wali'),
          valueOf(row, 'jumlah_siswa').isEmpty
              ? ''
              : '${valueOf(row, 'jumlah_siswa')} siswa',
        ],
        'jadwal' => [
          plain('hari'),
          '${valueOf(row, 'jam_mulai')}–${valueOf(row, 'jam_selesai')}',
          plain('id_kelas'),
          plain('id_guru'),
        ],
        'users' => [
          valueOf(row, 'username'),
          plain('role'),
          if (valueOf(row, 'status') == 'nonaktif') 'Nonaktif',
        ],
        _ => <String>[],
      },
    ].where((part) => part.isNotEmpty).join(' · ');
  }

  Widget _leading(RowData row) =>
      const {'siswa', 'guru', 'users'}.contains(kind)
      ? AvatarInisial(_title(row), radius: 20)
      : SizedBox(
          width: 40,
          child: Icon(switch (kind) {
            'kelas' => Icons.meeting_room_outlined,
            'jadwal' => Icons.calendar_today_outlined,
            _ => Icons.menu_book_outlined,
          }),
        );

  /// Tindakan yang jarang dipakai, dikumpulkan dengan penjelasannya.
  List<(IconData, String, String, VoidCallback)> get _more => [
    if (const {'siswa', 'guru', 'jadwal'}.contains(kind))
      (
        Icons.upload_file_outlined,
        'Impor Excel',
        'Tambah banyak data sekaligus',
        _import,
      ),
    if (kind == 'siswa' || kind == 'guru')
      (
        Icons.description_outlined,
        'Unduh template',
        'Berkas Excel kosong untuk diisi lalu diimpor',
        _template,
      ),
    if (kind == 'jadwal')
      (
        Icons.download_outlined,
        'Unduh Excel',
        'Simpan jadwal, ubah, lalu impor lagi',
        _downloadSchedules,
      ),
    if (kind == 'siswa')
      (
        Icons.school_outlined,
        'Naik kelas',
        'Pindahkan atau luluskan siswa sekaligus',
        _promote,
      ),
    if (kind == 'users')
      (
        Icons.group_add_outlined,
        'Buat akun massal',
        'Untuk siswa dan guru yang belum punya akun',
        _createAccounts,
      ),
    if (kind == 'jadwal')
      (
        Icons.delete_sweep_outlined,
        _class.isEmpty ? 'Kosongkan jadwal' : 'Kosongkan kelas ini',
        'Untuk ganti semester. Riwayat absensi tetap ada',
        _clearSchedules,
      ),
  ];

  Future<void> _showMore() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      children: [
        for (final (icon, title, detail, action) in _more)
          ListTile(
            leading: Icon(
              icon,
              color: action == _clearSchedules
                  ? Theme.of(context).colorScheme.error
                  : null,
            ),
            title: Text(title, style: _titleStyle),
            subtitle: Text(detail),
            onTap: () {
              Navigator.pop(context);
              action();
            },
          ),
      ],
    ),
  );

  static const _nouns = {
    'siswa': 'siswa',
    'guru': 'guru',
    'kelas': 'kelas',
    'mata_pelajaran': 'mata pelajaran',
    'jadwal': 'jadwal',
    'users': 'akun',
  };

  static const _sections = {
    'siswa': ('siswa', 'Siswa'),
    'guru': ('guru', 'Guru'),
    'akun': ('users', 'Akun'),
    'kelas': ('kelas', 'Kelas'),
    'mata-pelajaran': ('mata_pelajaran', 'Mapel'),
    'jadwal': ('jadwal', 'Jadwal'),
  };

  /// Dua baris sejajar: data orang di atas, data akademik di bawah.
  Widget _switcher(ValueChanged<String> open) {
    final entries = _sections.entries.toList();
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          children: [
            for (var start = 0; start < entries.length; start += 3)
              Row(
                children: [
                  for (final (index, entry)
                      in entries.sublist(start, start + 3).indexed) ...[
                    if (index > 0) const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: SizedBox(
                          width: double.infinity,
                          child: Text(
                            entry.value.$2,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        showCheckmark: false,
                        selected: entry.value.$1 == kind,
                        selectedColor: Brand.ink,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: entry.value.$1 == kind
                              ? Colors.white
                              : Brand.ink,
                        ),
                        onSelected: (_) {
                          if (entry.value.$1 != kind) open(entry.key);
                        },
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _actions(RowData row) => PopupMenuButton<String>(
    enabled: !_changing,
    tooltip: 'Tindakan',
    onSelected: (action) {
      if (action == 'ubah') {
        _form(row);
      } else if (action == 'detail') {
        _detail(row);
      } else if (action.startsWith('status:')) {
        _setState(row, action.substring(7));
      } else {
        _mutate(row, action);
      }
    },
    itemBuilder: (context) => [
      if (kind == 'users') ...[
        const PopupMenuItem(value: 'reset', child: Text('Reset kata sandi')),
        if (row['status'] == 'nonaktif')
          const PopupMenuItem(value: 'aktif', child: Text('Aktifkan'))
        else
          const PopupMenuItem(value: 'nonaktif', child: Text('Nonaktifkan')),
      ] else ...[
        if (kind == 'siswa')
          const PopupMenuItem(value: 'detail', child: Text('Lihat kehadiran')),
        const PopupMenuItem(value: 'ubah', child: Text('Ubah')),
        if (kind == 'siswa')
          for (final state in const {
            'aktif': 'Aktifkan kembali',
            'lulus': 'Tandai lulus',
            'keluar': 'Tandai pindah/keluar',
          }.entries)
            if (state.key != row['status_siswa'])
              PopupMenuItem(
                value: 'status:${state.key}',
                child: Text(state.value),
              ),
        const PopupMenuItem(value: 'hapus', child: Text('Hapus')),
      ],
    ],
  );
  @override
  Widget build(BuildContext context) => FeatureData(
    future: _data,
    onRetry: _reload,
    builder: (result) {
      final data = rows(result);
      final fields = switch (kind) {
        'siswa' => [...schemas[kind]!.take(4), 'status_akun'],
        'kelas' => [...schemas[kind]!, 'wali', 'jumlah_siswa'],
        _ => schemas[kind]!,
      };
      if (_column case final int col) {
        data.sort(
          (left, right) =>
              _value(left, fields[col]).compareTo(_value(right, fields[col])) *
              (_ascending ? 1 : -1),
        );
      }
      final paged = _pages.isNotEmpty || result['next'] is String;
      final filters = [
        if (kind == 'siswa' || kind == 'jadwal')
          DropdownButtonFormField<String>(
            initialValue: _class,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Kelas'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Semua kelas')),
              for (final entry in (_catalogs['kelas'] ?? {}).entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) {
              _class = value ?? '';
              _first();
            },
          ),
        if (kind == 'siswa')
          DropdownButtonFormField<String>(
            initialValue: _state,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Status'),
            items: [
              for (final entry in studentStates.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) {
              _state = value ?? 'aktif';
              _first();
            },
          ),
      ];
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          if (widget.onSwitch case final open?) ...[
            _switcher(open),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (term) {
              _query = term;
              _first();
            },
            decoration: InputDecoration(
              labelText: 'Cari data',
              suffixIcon: IconButton(
                icon: const Icon(Icons.search_outlined),
                tooltip: 'Cari',
                onPressed: () {
                  _query = _search.text;
                  _first();
                },
              ),
            ),
          ),
          if (filters.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                for (final (index, filter) in filters.indexed) ...[
                  if (index > 0) const SizedBox(width: 10),
                  Expanded(child: filter),
                ],
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                '${data.length} ${_nouns[kind]}${paged ? ' di halaman ini' : ''}',
                style: const TextStyle(color: Brand.muted),
              ),
              Wrap(
                spacing: 8,
                children: [
                  if (_more.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: _changing ? null : _showMore,
                      icon: const Icon(Icons.more_horiz_outlined),
                      label: const Text('Lainnya'),
                    ),
                  FilledButton.icon(
                    onPressed: _changing ? null : _form,
                    icon: const Icon(Icons.add_outlined),
                    label: const Text('Tambah'),
                  ),
                ],
              ),
            ],
          ),
          if (kind == 'jadwal') ...[
            const SizedBox(height: 12),
            SegmentTabs(
              labels: const ['Per hari', 'Daftar'],
              selected: _grid ? 0 : 1,
              onChanged: (index) {
                _grid = index == 0;
                _first();
              },
            ),
          ],
          const SizedBox(height: 12),
          if (data.isEmpty)
            const EmptyState(
              icon: Icons.search_off_outlined,
              title: 'Tidak ada data.',
              detail: 'Ubah pencarian atau tambah data.',
            ),
          if (_grid && data.isNotEmpty) ...[
            ..._week(data),
            if (result['next'] is String)
              const Text(
                'Hanya 500 jadwal pertama. Pilih satu kelas untuk melihat sisanya.',
              ),
          ],
          if (!_grid && (data.isNotEmpty || paged))
            AppDataTable(
              sortColumnIndex: _column,
              sortAscending: _ascending,
              columns: [
                for (final key in fields)
                  DataColumn(
                    label: Text(labelOf(key)),
                    onSort: (i, asc) => setState(() {
                      _column = i;
                      _ascending = asc;
                    }),
                  ),
                const DataColumn(label: Text('Tindakan')),
              ],
              rows: [
                for (final row in data)
                  DataRow(
                    cells: [
                      for (final key in fields)
                        DataCell(Text(_value(row, key))),
                      DataCell(_actions(row)),
                    ],
                  ),
              ],
              mobileCards: [
                if (data.isNotEmpty)
                  GroupCard([
                    for (final row in data)
                      ListTile(
                        minTileHeight: 64,
                        leading: _leading(row),
                        title: Text(_title(row), style: _titleStyle),
                        subtitle: _summary(row).isEmpty
                            ? null
                            : Text(
                                _summary(row),
                                style: const TextStyle(fontSize: 12),
                              ),
                        trailing: _actions(row),
                        onTap: _changing || kind == 'users'
                            ? null
                            : () => _form(row),
                      ),
                  ]),
              ],
              onPrevious: _pages.isEmpty
                  ? null
                  : () {
                      _pages.removeLast();
                      _reload();
                    },
              onNext: result['next'] is! String
                  ? null
                  : () {
                      _pages.add(result['next'] as String);
                      _reload();
                    },
            ),
        ],
      );
    },
  );
}

class _EditForm extends StatefulWidget {
  const _EditForm({
    required this.api,
    required this.kind,
    required this.catalogs,
    this.row,
  });
  final SchoolApi api;
  final String kind;
  final Map<String, Map<String, String>> catalogs;
  final RowData? row;
  @override
  State<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends State<_EditForm> {
  final _key = GlobalKey<FormState>();
  late final _values = <String, String>{
    for (final key in schemas[widget.kind]!)
      key: valueOf(widget.row ?? {}, key),
    if (widget.kind == 'users') 'role': 'siswa',
  };
  bool _busy = false;
  String? _error;
  List<String> get _fields => widget.kind != 'users'
      ? schemas[widget.kind]!
            .where(
              (key) =>
                  key != 'hari' || (_values['tanggal_jadwal'] ?? '').isEmpty,
            )
            .toList()
      : [
          'username',
          'nama',
          'role',
          if (['guru', 'siswa'].contains(_values['role'])) 'profil',
          'password',
        ];
  Map<String, String>? _options(String key) => switch (key) {
    'role' => roles,
    'profil' => widget.catalogs[_values['role']] ?? {},
    'jenis_kelamin' => genders,
    'hari' => {for (var i = 1; i <= 6; i++) '$i': weekdays[i]},
    _ => widget.catalogs[relations[key]],
  };
  Future<void> _save() async {
    if (_busy || !_key.currentState!.validate()) return;
    _key.currentState!.save();
    setState(() => _busy = true);
    try {
      final result = await widget.api.call(
        widget.kind == 'users' ? 'buatAkun' : 'simpanMaster',
        widget.kind == 'users'
            ? _values
            : {'jenis': widget.kind, 'id': widget.row?['id'], 'nilai': _values},
      );
      if (mounted) Navigator.pop(context, result);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = apiError(error);
          _busy = false;
        });
      }
    }
  }

  Widget _input(String key) {
    final choices = _options(key);
    final legacyTeacher =
        key == 'id_mapel_1' &&
        widget.row != null &&
        valueOf(widget.row!, key).isEmpty;
    final required = !optional.contains(key) && !legacyTeacher;
    final decoration = InputDecoration(
      labelText: '${labelOf(key)}${required ? ' *' : ''}',
    );
    String? validate(String? value) {
      if (required && (value ?? '').trim().isEmpty) {
        return 'Isi ${labelOf(key)}.';
      }
      if (key == 'password' && (value?.length ?? 0) < 8) {
        return 'Gunakan minimal 8 karakter.';
      }
      return null;
    }

    if (key == 'tanggal_jadwal') {
      final date = _values[key] ?? '';
      return InputDecorator(
        decoration: decoration,
        child: Row(
          children: [
            Expanded(
              child: TextButton.icon(
                onPressed: _busy
                    ? null
                    : () async {
                        final today = toWib();
                        final chosen = await showDatePicker(
                          context: context,
                          initialDate: DateTime.tryParse(date) ?? today,
                          firstDate: DateTime(2000),
                          lastDate: DateTime(today.year + 5, 12, 31),
                        );
                        if (chosen != null && mounted) {
                          setState(() {
                            _values[key] = dateKey(chosen);
                            _values['hari'] = '${chosen.weekday % 7}';
                          });
                        }
                      },
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  date.isEmpty
                      ? 'Pilih tanggal'
                      : date.split('-').reversed.join('/'),
                ),
              ),
            ),
            if (date.isNotEmpty)
              IconButton(
                tooltip: 'Ulangi mingguan',
                icon: const Icon(Icons.close_outlined),
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _values[key] = '';
                        if (_values['hari'] == '0') _values['hari'] = '';
                      }),
              ),
          ],
        ),
      );
    }
    if (key == 'jam_mulai' || key == 'jam_selesai') {
      return FormField<String>(
        key: ValueKey(key),
        initialValue: _values[key],
        validator: validate,
        builder: (field) => InputDecorator(
          decoration: decoration.copyWith(errorText: field.errorText),
          child: TextButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    final parts = (_values[key] ?? '').split(':');
                    final chosen = await showTimePicker(
                      context: context,
                      initialTime: parts.length == 2
                          ? TimeOfDay(
                              hour: int.parse(parts[0]),
                              minute: int.parse(parts[1]),
                            )
                          : const TimeOfDay(hour: 7, minute: 0),
                      builder: (context, child) => MediaQuery(
                        data: MediaQuery.of(context)
                            .copyWith(alwaysUse24HourFormat: true),
                        child: child!,
                      ),
                    );
                    if (chosen == null || !mounted) return;
                    final time =
                        '${chosen.hour.toString().padLeft(2, '0')}:${chosen.minute.toString().padLeft(2, '0')}';
                    _values[key] = time;
                    field.didChange(time);
                  },
            icon: const Icon(Icons.schedule_outlined),
            label: Text(
              field.value?.isNotEmpty == true
                  ? '${field.value} WIB'
                  : 'Pilih jam',
            ),
          ),
        ),
      );
    }
    if (choices != null) {
      return DropdownButtonFormField<String>(
        key: ValueKey(key == 'profil' ? _values['role'] : key),
        isExpanded: true,
        initialValue: choices.containsKey(_values[key]) ? _values[key] : null,
        decoration: decoration,
        validator: (value) =>
            key == 'id_mapel_2' &&
                (value?.isNotEmpty ?? false) &&
                value == _values['id_mapel_1']
            ? 'Pilih mata pelajaran yang berbeda.'
            : validate(value),
        items: [
          if (!required)
            const DropdownMenuItem(value: '', child: Text('Tidak ada')),
          for (final option in choices.entries)
            DropdownMenuItem(
              value: option.key,
              child: Text(option.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: _busy
            ? null
            : (value) => setState(() {
                _values[key] = value ?? '';
                if (key == 'role') _values.remove('profil');
              }),
      );
    }
    return TextFormField(
      key: ValueKey(key),
      initialValue: _values[key],
      decoration: decoration,
      obscureText: key == 'password',
      enabled: !_busy,
      validator: validate,
      onSaved: (value) => _values[key] = value ?? '',
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      '${widget.row == null ? 'Tambah' : 'Ubah'} ${_MasterScreenState._nouns[widget.kind]}',
    ),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final key in _fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _input(key),
              ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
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
