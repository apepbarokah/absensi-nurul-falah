import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/widgets/app_widgets.dart';
import 'report_export.dart';
import 'school_api.dart';

/// Tanpa huruf dan angka yang mirip, agar mudah disalin dari kertas.
String randomPassword([Random? random]) {
  const letters = 'abcdefghjkmnpqrstuvwxyz23456789';
  final source = random ?? Random.secure();
  return List.generate(
    8,
    (_) => letters[source.nextInt(letters.length)],
  ).join();
}

class AccountBatchScreen extends StatefulWidget {
  const AccountBatchScreen({super.key, required this.api});
  final SchoolApi api;
  @override
  State<AccountBatchScreen> createState() => _AccountBatchScreenState();
}

class _AccountBatchScreenState extends State<AccountBatchScreen> {
  static const _batch = 20;
  late Future<RowData> _data = _load();
  String _role = 'siswa';
  String _class = '';
  Map<String, String> _classes = {};
  List<RowData> _people = [];

  /// Kata sandi dibuat di perangkat ini. Bila jaringan putus saat akun sudah
  /// dibuat server, kata sandinya tetap diketahui dan ikut diunduh.
  final _sent = <String, RowData>{};
  final _created = <RowData>[];
  final _failed = <String, String>{};
  bool _busy = false;
  bool _saved = true;
  bool _unsure = false;
  int _done = 0;
  int _total = 0;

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
    final result = await Future.wait([_all(_role), _all('kelas')]);
    _classes = {
      for (final room in result[1])
        valueOf(room, 'id'): valueOf(room, 'nama_kelas'),
    };
    // Akun yang ternyata sudah jadi walau jawaban server tidak sampai.
    for (final person in result[0]) {
      final account = _sent[valueOf(person, 'id')];
      if (account != null && valueOf(person, 'uid').isNotEmpty) {
        _keep(account);
      }
    }
    _people = [
      for (final person in result[0])
        if (valueOf(person, 'uid').isEmpty) person,
    ];
    _unsure = false;
    return const {};
  }

  void _keep(RowData account) {
    final id = account['profil'] as String;
    _sent.remove(id);
    _failed.remove(id);
    _created.add(account);
    _saved = false;
  }

  void _reload() => setState(() {
    _data = _load();
  });

  List<RowData> get _selected => [
    for (final person in _people)
      if (_role == 'guru' ||
          _class.isEmpty ||
          valueOf(person, 'id_kelas') == _class)
        person,
  ];

  RowData _account(RowData person) {
    final student = _role == 'siswa';
    return {
      'profil': valueOf(person, 'id'),
      'nama': valueOf(person, student ? 'nama_siswa' : 'nama_guru'),
      'username': valueOf(
        person,
        student ? 'nisn' : 'nip',
      ).toLowerCase().replaceAll(RegExp(r'\s'), ''),
      // Kiriman ulang memakai kata sandi yang sama.
      'password': _sent[valueOf(person, 'id')]?['password'] ?? randomPassword(),
      'kelas': student
          ? _classes[valueOf(person, 'id_kelas')] ?? 'Tanpa kelas'
          : 'Guru',
    };
  }

  Future<void> _create() async {
    final people = _selected;
    if (_busy || people.isEmpty) return;
    final confirmed = await confirmAction(
      context,
      title: 'Buat ${people.length} akun?',
      message:
          'Username memakai ${_role == 'siswa' ? 'NISN' : 'NIP'}. Kata sandi '
          'dibuat acak dan hanya dapat diunduh dari halaman ini. Jangan tutup '
          'halaman sampai selesai.',
      action: 'Buat akun',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _failed.clear();
      _done = 0;
      _total = people.length;
    });
    Object? problem;
    try {
      for (var start = 0; start < people.length; start += _batch) {
        final accounts = [
          for (final person in people.skip(start).take(_batch))
            _account(person),
        ];
        for (final account in accounts) {
          _sent[account['profil'] as String] = account;
        }
        final result = await widget.api.call('buatAkunMassal', {
          'role': _role,
          'akun': [
            for (final account in accounts) {...account}..remove('kelas'),
          ],
        });
        for (final (index, reply) in (result['hasil'] as List).indexed) {
          final account = accounts[index];
          if (reply['ok'] == true) {
            _keep(account);
          } else {
            _sent.remove(account['profil']);
            _failed[account['profil'] as String] =
                '${account['nama']}: ${reply['pesan']}';
          }
        }
        if (!mounted) return;
        setState(() => _done += accounts.length);
      }
    } catch (error) {
      problem = error;
      _unsure = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _data = _load();
    });
    if (problem != null) {
      showAppSnackbar(
        context,
        '${apiError(problem)} Akun yang sudah jadi tidak hilang. Tekan Buat akun lagi untuk melanjutkan.',
        error: true,
      );
    } else {
      showAppSnackbar(
        context,
        '${_total - _failed.length} akun dibuat. Unduh kata sandinya sekarang.',
      );
    }
  }

  Future<void> _download() async {
    try {
      final box = context.findRenderObject() as RenderBox?;
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              createAccountExcel(_created),
              name: 'akun-baru.xlsx',
              mimeType: excelType,
            ),
          ],
          fileNameOverrides: ['akun-baru.xlsx'],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
      if (mounted && result.status != ShareResultStatus.dismissed) {
        setState(() => _saved = true);
      }
    } catch (_) {
      if (mounted) {
        showAppSnackbar(
          context,
          'Berkas gagal dibuat. Coba lagi.',
          error: true,
        );
      }
    }
  }

  Future<void> _leave() async {
    if (_busy) {
      showAppSnackbar(context, 'Tunggu sampai semua akun selesai dibuat.');
      return;
    }
    final leave = await confirmAction(
      context,
      title: 'Kata sandi belum diunduh',
      message:
          'Kata sandi akun yang baru dibuat akan hilang. Setelah itu, kata '
          'sandi hanya bisa direset satu per satu.',
      action: 'Tetap keluar',
    );
    if (!leave || !mounted) return;
    setState(() {
      _saved = true;
      _unsure = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context, true);
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy && _saved && !_unsure,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _leave();
    },
    child: Scaffold(
      appBar: AppBar(title: const Text('Buat akun massal')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Untuk'),
                  items: const [
                    DropdownMenuItem(value: 'siswa', child: Text('Siswa')),
                    DropdownMenuItem(value: 'guru', child: Text('Guru')),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) {
                          _role = value ?? 'siswa';
                          _class = '';
                          _failed.clear();
                          _reload();
                        },
                ),
                const SizedBox(height: 16),
                if (_busy) ...[
                  Text('Membuat akun: $_done dari $_total'),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: _total == 0 ? null : _done / _total,
                  ),
                ] else
                  FutureBuilder<RowData>(
                    future: _data,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const LinearProgressIndicator();
                      }
                      if (snapshot.hasError) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(apiError(snapshot.error!)),
                            TextButton(
                              onPressed: _reload,
                              child: const Text('Coba lagi'),
                            ),
                          ],
                        );
                      }
                      return _form();
                    },
                  ),
                if (_failed.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    '${_failed.length} akun gagal dibuat',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  for (final message in _failed.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(message),
                    ),
                ],
                if (_created.isNotEmpty && !_busy) ...[
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_created.length} akun baru',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Unduh daftar username dan kata sandi per kelas. '
                            'Daftar ini hilang setelah halaman ditutup. Hapus '
                            'berkasnya setelah dibagikan.',
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _download,
                            icon: const Icon(Icons.download_outlined),
                            label: const Text('Unduh Excel'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _form() {
    final count = _selected.length;
    final kind = _role == 'siswa' ? 'siswa' : 'guru';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_role == 'siswa') ...[
          DropdownButtonFormField<String>(
            key: const ValueKey('kelas-akun'),
            initialValue: _class,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Kelas'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Semua kelas')),
              for (final room in _classes.entries)
                DropdownMenuItem(
                  value: room.key,
                  child: Text(room.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) => setState(() => _class = value ?? ''),
          ),
          const SizedBox(height: 16),
        ],
        Text(
          count == 0
              ? 'Semua $kind di pilihan ini sudah punya akun.'
              : '$count $kind belum punya akun.',
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: count == 0 ? null : _create,
          child: Text(count == 0 ? 'Buat akun' : 'Buat $count akun'),
        ),
      ],
    );
  }
}
