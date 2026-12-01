import 'package:absensi_nurul_falah/features/report_export.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final attendance = [
    {
      'tanggal': DateTime.utc(2026, 11, 29, 17).millisecondsSinceEpoch,
      'jam_absen': DateTime.utc(2026, 11, 30, 0, 15).millisecondsSinceEpoch,
      'siswa': 'Nara Contoh',
      'kelas': 'XI Uji',
      'mapel': 'Matematika',
      'guru': 'Guru Contoh',
      'status_absensi': 'terlambat',
      'keterangan': 'Catatan dummy',
    },
  ];
  const from = '2026-11-01';
  const until = '2026-11-30';

  test('Excel mencatat nilai yang sama dan jumlah sebagai angka', () {
    final file = Excel.decodeBytes(
      createAttendanceExcel(attendance, from: from, until: until),
    );
    final sheet = file.tables.values.single;
    final record = sheet.rows[2].map((cell) => cell?.value.toString()).toList();
    expect(record, [
      '2026-11-30',
      'Nara Contoh',
      'XI Uji',
      'Matematika',
      'Guru Contoh',
      '07.15 WIB',
      'Terlambat',
      'Catatan dummy',
    ]);
    expect(
      sheet.rows[3][1]?.value,
      isA<IntCellValue>().having((value) => value.value, 'jumlah', 1),
    );
  });

  test('Rekap dan rapor dapat dibuat sebagai PDF', () async {
    for (final student in [null, 'Nara Contoh']) {
      final bytes = await createAttendancePdf(
        attendance,
        from: from,
        until: until,
        student: student,
      );
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      expect(bytes.length, greaterThan(500));
    }
  });
}
