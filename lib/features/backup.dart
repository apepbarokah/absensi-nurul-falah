import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/widgets/app_widgets.dart';
import 'school_api.dart';

/// Tabel anak lebih dulu, agar catatan yang masuk saat pencadangan berjalan
/// tidak pernah kehilangan induknya.
const backupTables = {
  'hari_libur': 'hari libur',
  'absensi_harian': 'absensi gerbang',
  'koreksi_absensi': 'riwayat koreksi',
  'absensi': 'absensi',
  'sesi_absensi': 'sesi',
  'jadwal': 'jadwal',
  'siswa': 'siswa',
  'guru': 'guru',
  'mata_pelajaran': 'mata pelajaran',
  'kelas': 'kelas',
  'users': 'daftar akun',
  'pengaturan_gerbang': 'pengaturan gerbang',
};

/// Mengunduh semua tabel menjadi satu berkas gzip berisi satu JSON per baris.
/// Tiap halaman langsung dipadatkan supaya memori HP tidak penuh. Baris
/// terakhir memuat jumlah data, sehingga berkas yang terpotong bisa dikenali.
Future<({Uint8List bytes, int total})> createBackup(
  Future<RowData> Function(String name, RowData data) call, {
  void Function(String label)? onProgress,
}) async {
  final output = BytesBuilder(copy: false);
  void write(RowData line) =>
      output.add(GZipEncoder().encode(utf8.encode('${jsonEncode(line)}\n'))!);
  final counts = <String, int>{};
  for (final MapEntry(key: table, value: label) in backupTables.entries) {
    onProgress?.call(label);
    counts[table] = 0;
    String? cursor;
    do {
      final page = await _retry(
        () => call('cadanganData', {'tabel': table, 'setelah': cursor}),
      );
      final data = page['rows'] as List;
      if (data.isNotEmpty) write({'tabel': table, 'rows': data});
      counts[table] = counts[table]! + data.length;
      cursor = page['next'] as String?;
    } while (cursor != null);
  }
  write({'selesai': true, 'jumlah': counts});
  return (
    bytes: output.takeBytes(),
    total: counts.values.fold(0, (sum, count) => sum + count),
  );
}

Future<RowData> _retry(Future<RowData> Function() action) async {
  for (var attempt = 0; ; attempt++) {
    try {
      return await action();
    } on SchoolError catch (error) {
      if (error.code != 'unavailable' || attempt == 2) rethrow;
    }
  }
}

class BackupCard extends StatefulWidget {
  const BackupCard({super.key, required this.api});
  final SchoolApi api;

  @override
  State<BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends State<BackupCard> {
  String? _progress;

  Future<void> _start() async {
    setState(() => _progress = 'Menyiapkan cadangan…');
    try {
      final backup = await createBackup(
        widget.api.call,
        onProgress: (label) {
          if (mounted) setState(() => _progress = 'Mengunduh $label…');
        },
      );
      if (!mounted) return;
      setState(() => _progress = 'Menyimpan berkas…');
      final name = 'cadangan-sia-${dateKey(toWib())}.jsonl.gz';
      final box = context.findRenderObject() as RenderBox?;
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              backup.bytes,
              name: name,
              mimeType: 'application/gzip',
            ),
          ],
          fileNameOverrides: [name],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
      if (!mounted || result.status == ShareResultStatus.dismissed) return;
      showAppSnackbar(
        context,
        '${backup.total} data dicadangkan. Simpan berkasnya di tempat aman.',
      );
    } catch (error) {
      if (mounted) {
        showAppSnackbar(
          context,
          error is SchoolError
              ? apiError(error)
              : 'Cadangan gagal dibuat. Coba lagi.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: ListTile(
      minTileHeight: 64,
      leading: const Icon(Icons.cloud_download_outlined),
      title: const Text(
        'Unduh cadangan data',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        _progress ?? 'Berisi data pribadi siswa. Kata sandi dan berkas lampiran tidak ikut.',
        style: const TextStyle(fontSize: 12),
      ),
      trailing: _progress == null
          ? const Icon(Icons.download_outlined)
          : const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
      onTap: _progress == null ? _start : null,
    ),
  );
}
