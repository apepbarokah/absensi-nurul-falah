import 'dart:typed_data';

import 'package:absensi_nurul_falah/core/widgets/app_widgets.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Rekap padat dirangkai menjadi baris lengkap', () {
    final result = expandReport({
      'sesi': {
        's1': {'tanggal': 1000, 'kelas': 'XI IPA', 'mapel': 'Fikih'},
      },
      'siswa': {
        'a': ['Alya', '1234567890'],
        'b': ['Bagas', '1234567891'],
      },
      'catatan': [
        ['s1', 'a', 'hadir', 2000, '', false],
        ['s1', 'b', 'izin', 3000, 'Acara', true],
      ],
    });
    expect(result.first['id'], 's1_a');
    expect(result.first['kelas'], 'XI IPA');
    expect(result.first['siswa'], 'Alya');
    expect(result.first.containsKey('lampiran'), isFalse);
    expect(result.last['lampiran'], isTrue);
    expect(presence(result), .5);
  });

  test('Baris ringkasan dihitung memakai jumlahnya', () {
    final summary = [
      {'status_absensi': 'hadir', 'n': 6},
      {'status_absensi': 'terlambat', 'n': 3},
      {'status_absensi': 'alpa', 'n': 1},
    ];
    expect(countOf(summary), 10);
    expect(countOf(summary, {AttendanceStatus.alpa}), 1);
    expect(presence(summary), .9);
    expect(presence([]), 0);
  });

  test('Jenis lampiran dibaca dari isi berkas', () {
    expect(
      attachmentType(Uint8List.fromList('%PDF-1.4'.codeUnits)),
      'application/pdf',
    );
    expect(
      attachmentType(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0])),
      'image/jpeg',
    );
    expect(attachmentType(Uint8List.fromList('<html>'.codeUnits)), isNull);
  });
}
