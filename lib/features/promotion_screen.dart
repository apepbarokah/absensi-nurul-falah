import 'package:material_ui/material_ui.dart';

import '../core/widgets/app_widgets.dart';
import 'school_api.dart';

const graduated = 'lulus';

int _level(RowData room) => switch (valueOf(room, 'tingkat').toUpperCase()) {
  'X' || '10' => 10,
  'XI' || '11' => 11,
  'XII' || '12' => 12,
  _ => 0,
};

/// Tujuan awal yang jelas saja: kelas XII lulus, kelas lain naik satu tingkat
/// bila hanya ada satu kelas dengan jurusan yang sama. Sisanya dipilih admin.
Map<String, String> suggestTargets(List<RowData> rooms) {
  final targets = <String, String>{};
  for (final room in rooms) {
    final level = _level(room);
    if (level == 12) targets[valueOf(room, 'id')] = graduated;
    if (level == 0 || level == 12) continue;
    final major = valueOf(room, 'jurusan').toLowerCase();
    final matches = rooms.where(
      (other) =>
          _level(other) == level + 1 &&
          valueOf(other, 'jurusan').toLowerCase() == major,
    );
    final rivals = rooms.where(
      (other) =>
          _level(other) == level &&
          valueOf(other, 'jurusan').toLowerCase() == major,
    );
    if (matches.length == 1 && rivals.length == 1) {
      targets[valueOf(room, 'id')] = valueOf(matches.first, 'id');
    }
  }
  return targets;
}

class PromotionScreen extends StatefulWidget {
  const PromotionScreen({super.key, required this.api});
  final SchoolApi api;
  @override
  State<PromotionScreen> createState() => _PromotionScreenState();
}

class _PromotionScreenState extends State<PromotionScreen> {
  late Future<RowData> _data = _load();
  List<RowData> _rooms = [];
  Map<String, List<RowData>> _students = {};
  Map<String, String> _targets = {};
  final _staying = <String>{};
  bool _busy = false;

  Future<List<RowData>> _all(String kind) async {
    final result = <RowData>[];
    String? cursor;
    do {
      final page = await widget.api.call('dataMaster', {
        'jenis': kind,
        'cursor': cursor,
        'ukuran': '500',
      });
      result.addAll(rows(page));
      cursor = page['next'] as String?;
    } while (cursor != null);
    return result;
  }

  Future<RowData> _load() async {
    final result = await Future.wait([_all('kelas'), _all('siswa')]);
    _rooms = result[0]
      ..sort((a, b) {
        final level = _level(b).compareTo(_level(a));
        return level != 0
            ? level
            : valueOf(a, 'nama_kelas').compareTo(valueOf(b, 'nama_kelas'));
      });
    _students = {};
    for (final student in result[1]) {
      _students
          .putIfAbsent(valueOf(student, 'id_kelas'), () => [])
          .add(student);
    }
    _targets = suggestTargets(_rooms);
    _staying.clear();
    return const {};
  }

  void _reload() => setState(() {
    _data = _load();
  });

  String _name(String id) => valueOf(
    _rooms.firstWhere((room) => valueOf(room, 'id') == id),
    'nama_kelas',
  );

  List<String> _moving(String room) => [
    for (final student in _students[room] ?? const <RowData>[])
      if (!_staying.contains(valueOf(student, 'id'))) valueOf(student, 'id'),
  ];

  List<RowData> get _plan => [
    for (final room in _rooms)
      if ((_targets[valueOf(room, 'id')], _moving(valueOf(room, 'id')))
          case (final String target, final moving) when moving.isNotEmpty)
        {
          'dari': valueOf(room, 'id'),
          if (target == graduated) 'lulus': true else 'ke': target,
          'siswa': moving,
        },
  ];

  Future<void> _submit() async {
    final plan = _plan;
    if (_busy || plan.isEmpty) return;
    // Kelas tujuan yang siswanya belum diatur akan berisi dua angkatan.
    final mixed = {
      for (final move in plan)
        if (move['ke'] case final String target
            when _targets[target] == null &&
                (_students[target]?.isNotEmpty ?? false))
          target,
    };
    final confirmed = await confirmAction(
      context,
      title: 'Proses kenaikan kelas?',
      message: [
        for (final move in plan)
          '${_name(move['dari'] as String)} → '
              '${move['lulus'] == true ? 'Lulus' : _name(move['ke'] as String)}: '
              '${(move['siswa'] as List).length} siswa',
        for (final room in mixed)
          '\nPerhatian: ${_name(room)} masih berisi '
              '${_students[room]!.length} siswa lama yang belum dipindah.',
      ].join('\n'),
      action: 'Proses',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await widget.api.call('naikKelas', {'pindah': plan});
      if (!mounted) return;
      showAppSnackbar(
        context,
        '${result['naik']} siswa naik kelas, ${result['lulus']} siswa lulus.',
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      showAppSnackbar(context, apiError(error), error: true);
      setState(() => _busy = false);
    }
  }

  /// Daftar siswa satu kelas untuk menandai yang tinggal kelas.
  Future<void> _pickStaying(RowData room) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => StatefulBuilder(
      builder: (context, redraw) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .8,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(
              'Siswa ${valueOf(room, 'nama_kelas')}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const Text('Hapus centang siswa yang tinggal kelas.'),
            const SizedBox(height: 8),
            for (final student in _students[valueOf(room, 'id')]!)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(valueOf(student, 'nama_siswa')),
                subtitle: Text(valueOf(student, 'nisn')),
                value: !_staying.contains(valueOf(student, 'id')),
                onChanged: (value) {
                  final key = valueOf(student, 'id');
                  setState(
                    () => value == true
                        ? _staying.remove(key)
                        : _staying.add(key),
                  );
                  redraw(() {});
                },
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Selesai'),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _room(RowData room) {
    final id = valueOf(room, 'id');
    final students = _students[id]!;
    final staying = students.length - _moving(id).length;
    final target = _targets[id];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${valueOf(room, 'nama_kelas')} · ${students.length} siswa',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('tujuan-$id'),
              initialValue: target ?? '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Tujuan'),
              items: [
                const DropdownMenuItem(
                  value: '',
                  child: Text('Tidak diproses'),
                ),
                const DropdownMenuItem(value: graduated, child: Text('Lulus')),
                for (final other in _rooms)
                  if (valueOf(other, 'id') != id)
                    DropdownMenuItem(
                      value: valueOf(other, 'id'),
                      child: Text(
                        valueOf(other, 'nama_kelas'),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() {
                      if (value == null || value.isEmpty) {
                        _targets.remove(id);
                      } else {
                        _targets[id] = value;
                      }
                    }),
            ),
            if (target != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _pickStaying(room),
                icon: const Icon(Icons.people_outline_rounded),
                label: Text(
                  staying == 0
                      ? 'Semua siswa ikut. Ubah'
                      : '$staying siswa tinggal kelas. Ubah',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Naik kelas')),
    body: SafeArea(
      child: FeatureData(
        future: _data,
        onRetry: _reload,
        builder: (_) {
          final filled = [
            for (final room in _rooms)
              if (_students[valueOf(room, 'id')]?.isNotEmpty ?? false) room,
          ];
          if (filled.isEmpty) {
            return const EmptyState(
              icon: Icons.school_rounded,
              title: 'Belum ada siswa aktif.',
              detail: 'Tambah siswa di Data Master.',
            );
          }
          final total = _plan.fold<int>(
            0,
            (sum, move) => sum + (move['siswa'] as List).length,
          );
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const Text(
                          'Periksa tujuan setiap kelas. Semua kelas diproses '
                          'sekaligus. Riwayat absensi tetap tersimpan. Wali '
                          'kelas dan jadwal tidak ikut berubah.',
                        ),
                        const SizedBox(height: 12),
                        for (final room in filled) _room(room),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _busy || total == 0 ? null : _submit,
                        child: Text(
                          _busy ? 'Memproses…' : 'Proses $total siswa',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
