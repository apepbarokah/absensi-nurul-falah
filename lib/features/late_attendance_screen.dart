import 'package:material_ui/material_ui.dart';

import '../core/widgets/app_widgets.dart';
import 'school_api.dart';

String lessonTime(RowData row) =>
    '${valueOf(row, 'jam_mulai')}–${valueOf(row, 'jam_selesai')}'.replaceAll(
      ':',
      '.',
    );

/// Membuka pengisian susulan. Bernilai true bila absensinya tersimpan.
Future<bool> openLateAttendance(
  BuildContext context,
  SchoolApi api,
  RowData lesson,
) async =>
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => LateAttendanceScreen(api: api, lesson: lesson),
      ),
    ) ??
    false;

/// Pelajaran milik guru yang absensinya terlewat dalam 7 hari terakhir.
class MissedLessonsScreen extends StatefulWidget {
  const MissedLessonsScreen({super.key, required this.api});
  final SchoolApi api;
  @override
  State<MissedLessonsScreen> createState() => _MissedLessonsScreenState();
}

class _MissedLessonsScreenState extends State<MissedLessonsScreen> {
  late Future<RowData> _future = widget.api.call('jadwalSaya');

  void _refresh() => setState(() {
    _future = widget.api.call('jadwalSaya');
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Absensi terlewat')),
    body: FeatureData(
      keepPrevious: true,
      future: _future,
      onRetry: _refresh,
      builder: (data) {
        final lessons = rows({'rows': data['terlewat']});
        if (lessons.isEmpty) {
          return const EmptyState(
            icon: Icons.check_circle_outline_rounded,
            title: 'Tidak ada absensi yang terlewat.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text(
              'Pelajaran 7 hari terakhir yang belum diabsen. Setelah lewat 7 hari, hanya admin yang bisa mengisinya.',
            ),
            const SizedBox(height: 12),
            for (final row in lessons)
              Card(
                child: ListTile(
                  title: Text(
                    '${valueOf(row, 'kelas')} \u00b7 ${valueOf(row, 'mapel')}',
                  ),
                  subtitle: Text(
                    '${longDate(DateTime.parse(valueOf(row, 'tanggal')))} \u00b7 ${lessonTime(row)}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    if (await openLateAttendance(context, widget.api, row) &&
                        mounted) {
                      _refresh();
                    }
                  },
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// Mengisi absensi satu kelas sekaligus untuk pelajaran yang sudah lewat.
class LateAttendanceScreen extends StatefulWidget {
  const LateAttendanceScreen({
    super.key,
    required this.api,
    required this.lesson,
  });
  final SchoolApi api;
  final RowData lesson;
  @override
  State<LateAttendanceScreen> createState() => _LateAttendanceScreenState();
}

class _LateAttendanceScreenState extends State<LateAttendanceScreen> {
  final _status = <String, AttendanceStatus>{};
  final _notes = <String, String>{};
  bool _busy = false;
  bool _changed = false;
  String? _error;
  late Future<RowData> _future = _load();

  RowData get _target => {
    'id_jadwal': widget.lesson['id_jadwal'],
    'tanggal': widget.lesson['tanggal'],
  };

  Future<RowData> _load() async {
    final result = await widget.api.call('siapkanSusulan', _target);
    _status.clear();
    _notes.clear();
    _changed = false;
    for (final row in rows(result)) {
      final id = valueOf(row, 'id_siswa');
      final status = parseStatus(row['status']);
      if (status != null) _status[id] = status;
      _notes[id] = valueOf(row, 'keterangan');
    }
    return result;
  }

  static bool _excused(AttendanceStatus? status) =>
      status == AttendanceStatus.izin || status == AttendanceStatus.sakit;

  Future<void> _save(List<RowData> students) async {
    for (final row in students) {
      final id = valueOf(row, 'id_siswa');
      if (_excused(_status[id]) && (_notes[id] ?? '').trim().isEmpty) {
        setState(
          () => _error =
              'Isi keterangan ${_status[id]!.label} untuk ${valueOf(row, 'siswa')}.',
        );
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.call('simpanSusulan', {
        ..._target,
        'rows': [
          for (final row in students)
            {
              'id_siswa': row['id_siswa'],
              'status': _status[valueOf(row, 'id_siswa')]!.name,
              if (_excused(_status[valueOf(row, 'id_siswa')]))
                'keterangan': _notes[valueOf(row, 'id_siswa')],
            },
        ],
      });
      if (!mounted) return;
      showAppSnackbar(context, 'Absensi susulan tersimpan.');
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = apiError(error);
          _busy = false;
        });
      }
    }
  }

  Future<void> _leave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Buang isian?'),
        content: const Text('Absensi susulan ini belum disimpan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Lanjut mengisi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Buang'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context, false);
  }

  Widget _student(RowData row) {
    final id = valueOf(row, 'id_siswa');
    return Card(
      key: ValueKey(id),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              valueOf(row, 'siswa'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(
              [
                'NISN ${valueOf(row, 'nisn')}',
                if (row['jam_datang'] != null)
                  'Datang di gerbang ${clockWib(row['jam_datang'])}',
              ].join(' \u00b7 '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final status in AttendanceStatus.values)
                  ChoiceChip(
                    label: Text(status.label),
                    selected: _status[id] == status,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() {
                            _status[id] = status;
                            _changed = true;
                            _error = null;
                          }),
                  ),
              ],
            ),
            if (_excused(_status[id])) ...[
              const SizedBox(height: 8),
              TextFormField(
                initialValue: _notes[id],
                enabled: !_busy,
                maxLength: 240,
                decoration: const InputDecoration(
                  labelText: 'Keterangan *',
                  counterText: '',
                ),
                onChanged: (value) {
                  _notes[id] = value;
                  _changed = true;
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_changed && !_busy,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && !_busy) _leave();
    },
    child: Scaffold(
      appBar: AppBar(title: const Text('Absensi susulan')),
      body: FeatureData(
        future: _future,
        onRetry: () => setState(() {
          _future = _load();
        }),
        builder: (data) {
          final students = rows(data);
          if (students.isEmpty) {
            return const EmptyState(
              icon: Icons.people_outline_rounded,
              title: 'Kelas ini belum punya siswa aktif.',
            );
          }
          final left = students
              .where((row) => !_status.containsKey(valueOf(row, 'id_siswa')))
              .length;
          return Column(
            children: [
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(24),
                  itemCount: students.length + 1,
                  itemBuilder: (context, index) {
                    if (index > 0) return _student(students[index - 1]);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SectionHeader(
                          '${valueOf(data, 'kelas')} \u00b7 ${valueOf(data, 'mapel')}',
                        ),
                        Text(
                          '${longDate(DateTime.parse(valueOf(widget.lesson, 'tanggal')))} \u00b7 ${lessonTime(widget.lesson)} \u00b7 ${valueOf(data, 'guru')}',
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Izin dan sakit dari gerbang sudah terisi. Setelah disimpan, perubahan dicatat sebagai koreksi.',
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _busy || left == 0
                              ? null
                              : () => setState(() {
                                  for (final row in students) {
                                    _status.putIfAbsent(
                                      valueOf(row, 'id_siswa'),
                                      () => AttendanceStatus.hadir,
                                    );
                                  }
                                  _changed = true;
                                }),
                          icon: const Icon(Icons.done_all_rounded),
                          label: const Text('Tandai sisanya Hadir'),
                        ),
                        const SizedBox(height: 12),
                      ],
                    );
                  },
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      FilledButton(
                        onPressed: _busy || left > 0
                            ? null
                            : () => _save(students),
                        child: Text(
                          _busy
                              ? 'Menyimpan…'
                              : left > 0
                              ? '$left siswa belum diisi'
                              : 'Simpan absensi ${students.length} siswa',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
