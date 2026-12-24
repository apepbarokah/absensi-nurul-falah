import 'dart:convert';

import 'package:absensi_nurul_falah/features/backup.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

/// Membaca setiap bagian gzip. Berkas gabungan dibaca utuh oleh skrip pemulihan.
List<Map<String, dynamic>> lines(List<int> bytes) {
  final result = <Map<String, dynamic>>[];
  final starts = [
    for (var i = 0; i < bytes.length - 2; i++)
      if (bytes[i] == 0x1f && bytes[i + 1] == 0x8b && bytes[i + 2] == 8) i,
    bytes.length,
  ];
  for (var i = 0; i < starts.length - 1; i++) {
    final part = GZipDecoder().decodeBytes(
      bytes.sublist(starts[i], starts[i + 1]),
    );
    result.add(jsonDecode(utf8.decode(part)) as Map<String, dynamic>);
  }
  return result;
}

void main() {
  test('Cadangan memuat semua halaman dan mencoba ulang saat putus', () async {
    var failures = 2;
    final result = await createBackup((name, data) async {
      expect(name, 'cadanganData');
      if (data['tabel'] != 'siswa') return {'rows': [], 'next': null};
      if (data['setelah'] == null) {
        return {
          'rows': [
            {'id': 'a', 'nama_siswa': 'Nur’aini'},
          ],
          'next': 'a',
        };
      }
      if (failures-- > 0) throw const SchoolError('unavailable');
      return {
        'rows': [
          {'id': 'b'},
        ],
        'next': null,
      };
    });
    expect(result.total, 2);
    final content = lines(result.bytes);
    expect(content.length, 3);
    expect(content[0]['rows'][0]['nama_siswa'], 'Nur’aini');
    expect(content[1]['rows'][0]['id'], 'b');
    expect(content.last['selesai'], true);
    expect(content.last['jumlah'], hasLength(backupTables.length));
    expect(content.last['jumlah']['siswa'], 2);
  });

  test('Cadangan berhenti bila server menolak', () {
    expect(
      createBackup(
        (_, _) async => throw const SchoolError('permission-denied'),
      ),
      throwsA(isA<SchoolError>()),
    );
  });
}
