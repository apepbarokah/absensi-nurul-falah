import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/widgets/app_widgets.dart';
import '../core/widgets/motion.dart';

typedef RowData = Map<String, dynamic>;

const _configuredUrl = String.fromEnvironment('SUPABASE_URL');
const _configuredKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const _demoPort = 54321;

/// Tombol bantu demo, misalnya salin kode QR, hanya muncul pada mode ini.
const demoMode =
    bool.fromEnvironment('ABSENSI_DEMO') ||
    (_configuredUrl == '' && !kReleaseMode);

/// Build tanpa konfigurasi memakai server demo di komputer pengembangan.
Future<({String url, String key})> backendConfig() async {
  if (_configuredUrl.isNotEmpty && _configuredKey.isNotEmpty) {
    return (url: _configuredUrl, key: _configuredKey);
  }
  if (kReleaseMode || _configuredUrl.isNotEmpty) {
    throw const SchoolError(
      'failed-precondition',
      'Alamat server belum diatur. Hubungi pengelola aplikasi.',
    );
  }
  // HP memakai adb reverse, sedangkan Android Emulator memakai alias host.
  final hosts = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? ['127.0.0.1', '10.0.2.2']
      : ['127.0.0.1'];
  for (final host in hosts) {
    final url = 'http://$host:$_demoPort';
    try {
      final response = await http
          .get(Uri.parse('$url/'))
          .timeout(const Duration(seconds: 3));
      if (response.statusCode == 200) return (url: url, key: 'demo-lokal');
    } catch (_) {
      // Coba alamat berikutnya.
    }
  }
  throw const SchoolError(
    'failed-precondition',
    'Server demo belum berjalan. Jalankan scripts/demo-supabase.ps1 lalu tekan Coba lagi.',
  );
}

class SchoolError implements Exception {
  const SchoolError(this.code, [this.message, this.details]);
  final String code;
  final String? message;
  final dynamic details;
}

class SchoolApi {
  SchoolApi(this._client);
  final SupabaseClient _client;
  static const _accountCalls = {'buatAkun', 'buatAkunMassal', 'kelolaAkun'};

  Future<RowData> call(String name, [RowData data = const {}]) async {
    final result = switch (name) {
      'simpanAbsensiManual' ||
      'koreksiAbsensi' ||
      'inputIzinSakit' => await _saveAttendance(name, data),
      'bukaLampiran' => await _openAttachment(data),
      _ => await _send(name, data),
    };
    if (name != 'rekapAbsensi') return result;
    return result['ringkas'] == null
        ? {'rows': expandReport(result)}
        : {'rows': result['ringkas'], 'ringkas': true};
  }

  StorageFileApi get _files => _client.storage.from('lampiran');

  Future<RowData> _send(String name, RowData data) => _guard(() async {
    final result = _accountCalls.contains(name)
        ? (await _client.functions.invoke(
            'kelola-akun',
            body: {'nama': name, 'data': data},
          )).data
        : await _client.rpc<dynamic>(name, params: {'data': data});
    return Map<String, dynamic>.from(result as Map);
  });

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(const Duration(seconds: 45));
    } on PostgrestException catch (error) {
      if (error.code == 'P0001') {
        final details = error.details;
        throw SchoolError(
          error.hint ?? 'unknown',
          error.message,
          details is String && details.startsWith('{')
              ? jsonDecode(details)
              : null,
        );
      }
      if (error.code == '42501' ||
          (error.code?.startsWith('PGRST30') ?? false)) {
        throw const SchoolError('unauthenticated', 'Silakan masuk kembali.');
      }
      throw const SchoolError('internal');
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['kode'] is String) {
        throw SchoolError(
          details['kode'] as String,
          details['pesan'] as String?,
        );
      }
      throw const SchoolError('internal');
    } on StorageException {
      throw const SchoolError(
        'failed-precondition',
        'Lampiran gagal diproses. Gunakan PDF, JPG, atau PNG hingga 2 MB.',
      );
    } on AuthRetryableFetchException {
      throw const SchoolError('unavailable');
    } on AuthException {
      throw const SchoolError('unauthenticated', 'Silakan masuk kembali.');
    } on http.ClientException {
      throw const SchoolError('unavailable');
    } on TimeoutException {
      throw const SchoolError('unavailable');
    }
  }

  /// Berkas diunggah ke penyimpanan privat lebih dulu, lalu dicatat.
  Future<RowData> _saveAttendance(String name, RowData data) async {
    final file = data['lampiran'] as Map?;
    String? path;
    var payload = data;
    if (file != null) {
      final bytes = base64Decode(file['bytes'] as String);
      final type = attachmentType(bytes);
      if (type == null || bytes.length > 2 * 1024 * 1024) {
        throw const SchoolError(
          'invalid-argument',
          'Gunakan PDF, PNG, atau JPG maksimal 2 MB.',
        );
      }
      final random = Random.secure();
      final key = List.generate(
        32,
        (_) => random.nextInt(16).toRadixString(16),
      ).join();
      path = '${data['id_sesi']}/${data['id_siswa']}/$key';
      await _guard(
        () => _files.uploadBinary(
          path!,
          bytes,
          fileOptions: FileOptions(contentType: type),
        ),
      );
      payload = {
        ...data,
        'lampiran': {'path': path, 'name': file['name'], 'type': type},
      };
    }
    final RowData result;
    try {
      result = await _send(name, payload);
    } catch (_) {
      await _discard(path);
      rethrow;
    }
    await _discard(result['hapus_lampiran'] as String?);
    return result;
  }

  /// Server menolak penghapusan berkas yang masih dipakai catatan absensi.
  Future<void> _discard(String? path) async {
    if (path == null) return;
    try {
      await _files.remove([path]);
    } catch (_) {
      debugPrint('Pembersihan lampiran tertunda.');
    }
  }

  Future<RowData> _openAttachment(RowData data) async {
    final file = await _send('bukaLampiran', data);
    final bytes = await _guard(() => _files.download(file['path'] as String));
    return {...file, 'bytes': base64Encode(bytes)};
  }
}

String? attachmentType(Uint8List bytes) {
  bool starts(List<int> signature) =>
      bytes.length >= signature.length &&
      listEquals(bytes.sublist(0, signature.length), signature);
  if (starts([0x25, 0x50, 0x44, 0x46, 0x2d])) return 'application/pdf';
  if (starts([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
    return 'image/png';
  }
  return starts([0xff, 0xd8, 0xff]) ? 'image/jpeg' : null;
}

/// Merangkai rekap padat dari server menjadi satu baris per catatan.
List<RowData> expandReport(RowData report) {
  final sessions = report['sesi'] as Map;
  final students = report['siswa'] as Map;
  return [
    for (final entry in (report['catatan'] as List).cast<List<dynamic>>())
      {
        for (final key in const [
          'tanggal',
          'id_kelas',
          'id_mapel',
          'kelas',
          'mapel',
          'guru',
          'susulan',
        ])
          key: (sessions[entry[0]] as Map)[key],
        'id': '${entry[0]}_${entry[1]}',
        'id_sesi': entry[0],
        'id_siswa': entry[1],
        'siswa': (students[entry[1]] as List)[0],
        'nisn': (students[entry[1]] as List)[1],
        'status_absensi': entry[2],
        'jam_absen': entry[3],
        'keterangan': entry[4],
        if (entry[5] == true) 'lampiran': true,
      },
  ];
}

List<RowData> rows(RowData value) => (value['rows'] as List? ?? [])
    .map((item) => Map<String, dynamic>.from(item as Map))
    .toList();
String valueOf(RowData row, String key) => row[key]?.toString() ?? '';
String apiError(Object error) => error is SchoolError
    ? switch (error.code) {
        'unavailable' || 'network-request-failed' =>
          'Koneksi gagal. Periksa jaringan lalu coba lagi.',
        'internal' ||
        'unknown' => 'Layanan gagal merespons. Coba lagi atau hubungi admin.',
        _ => error.message ?? 'Tindakan gagal. Coba lagi.',
      }
    : 'Data gagal dimuat. Periksa koneksi lalu coba lagi.';

DateTime toWib([Object? value]) =>
    (value is num
            ? DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true)
            : DateTime.now().toUtc())
        .add(const Duration(hours: 7));
String dateKey(DateTime value) => value.toIso8601String().substring(0, 10);
String clockWib(Object? value) {
  if (value is! num) return '—';
  final date = toWib(value);
  return '${date.hour.toString().padLeft(2, '0')}.${date.minute.toString().padLeft(2, '0')} WIB';
}

bool scheduleOccursOn(RowData row, DateTime date) {
  final specificDate = valueOf(row, 'tanggal_jadwal');
  return specificDate.isEmpty
      ? int.tryParse(valueOf(row, 'hari')) == date.weekday % 7
      : specificDate == dateKey(date);
}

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

/// Contoh: 25 Desember 2026.
String longDate(DateTime date) =>
    '${date.day} ${months[date.month - 1]} ${date.year}';

const weekdays = [
  'Minggu',
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
];
AttendanceStatus? parseStatus(Object? value) =>
    AttendanceStatus.values.where((entry) => entry.name == value).firstOrNull;

/// Jumlah catatan. Baris ringkasan dari server membawa jumlahnya di kolom `n`.
int countOf(Iterable<RowData> data, [Set<AttendanceStatus>? statuses]) =>
    data.fold(
      0,
      (total, row) =>
          statuses == null ||
              statuses.any((status) => status.name == row['status_absensi'])
          ? total + ((row['n'] as num?)?.toInt() ?? 1)
          : total,
    );

double presence(List<RowData> data) => data.isEmpty
    ? 0
    : countOf(data, {AttendanceStatus.hadir, AttendanceStatus.terlambat}) /
          countOf(data);
String group(double value) => value >= .9
    ? 'Baik'
    : value >= .75
    ? 'Perlu perhatian'
    : 'Rawan';
Map<String, List<RowData>> grouped(List<RowData> data, String field) {
  final result = <String, List<RowData>>{};
  for (final row in data) {
    (result[valueOf(row, field)] ??= []).add(row);
  }
  return result;
}

class FeatureData extends StatelessWidget {
  const FeatureData({
    super.key,
    required this.future,
    required this.onRetry,
    required this.builder,
    this.keepPrevious = false,
  });
  final Future<RowData> future;
  final VoidCallback onRetry;
  final Widget Function(RowData) builder;
  final bool keepPrevious;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting &&
          (!keepPrevious || !snapshot.hasData)) {
        return const SkeletonList();
      }
      if (snapshot.hasError) {
        return ErrorState(message: apiError(snapshot.error!), onRetry: onRetry);
      }
      return FadeSlideIn(child: builder(snapshot.data ?? {}));
    },
  );
}
