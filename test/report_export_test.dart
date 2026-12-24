import 'dart:async';

import 'package:absensi_nurul_falah/features/report_export.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

List<RowData> records(int count, {String note = '', int rooms = 1}) => [
  for (var i = 0; i < count; i++)
    {
      'tanggal': DateTime.utc(2026, 7, 1 + i ~/ 200).millisecondsSinceEpoch,
      'id_siswa': 'siswa-${i % (35 * rooms)}',
      'siswa': 'Siswa Contoh ${i % (35 * rooms)}',
      'nisn': '${9000000000 + i % (35 * rooms)}',
      'id_kelas': 'kelas-${i % rooms}',
      'kelas': 'XI IPA ${i % rooms}',
      'id_mapel': 'mapel-${i % 12}',
      'mapel': 'Mapel ${i % 12}',
      'guru': 'Bu Rani',
      'jam_absen': DateTime.utc(2026, 7, 1, 1).millisecondsSinceEpoch,
      'status_absensi': i % 5 == 0 ? 'alpa' : 'hadir',
      'keterangan': note,
    },
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const info = ReportInfo(
    from: '2026-07-01',
    until: '2026-12-31',
    principal: 'Bu Dewi',
    homeroom: {'kelas-0': 'Bu Rani'},
  );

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

  test('Excel mencatat nilai yang sama dan jumlah sebagai angka', () {
    final file = Excel.decodeBytes(createAttendanceExcel(attendance, info));
    final record = file['XI Uji 1'].rows[1]
        .map((cell) => cell?.value.toString())
        .toList();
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
      file['Ringkasan'].rows[2][8]?.value,
      isA<IntCellValue>().having((value) => value.value, 'jumlah', 1),
    );
  });

  test('Rekap dan rapor dapat dibuat sebagai PDF', () async {
    for (final create in [createAttendancePdf, createStudentPdf]) {
      final bytes = await create(attendance, info);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      expect(bytes.length, greaterThan(500));
    }
  });

  test('PDF kelas dan rapor tetap jadi untuk data besar', () async {
    for (final data in [records(6000), records(40000, rooms: 7)]) {
      final bytes = await createAttendancePdf(data, info);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    }
    final student = records(35000).where((row) => row['id_siswa'] == 'siswa-0');
    expect(student.length, 1000);
    expect(await createStudentPdf(student.toList(), info), isNotEmpty);
  });

  test('tanda baca khusus dan emoji tidak memicu huruf hilang', () async {
    final log = <String>[];
    await runZoned(
      () => createStudentPdf(
        records(10, note: 'Izin ke Qur’an center — “demam” 😀'),
        info,
      ),
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) => log.add(line),
      ),
    );
    expect(log, isEmpty);
  });

  test('Excel memuat ringkasan benar dan jam Alpa kosong', () {
    final book = Excel.decodeBytes(createAttendanceExcel(records(70), info));
    final summary = book['Ringkasan'].rows;
    expect(summary.length, 2 + 35);
    expect(summary[2].map((cell) => '${cell?.value}').toList(), [
      'XI IPA 0',
      'Siswa Contoh 0',
      '9000000000',
      '0',
      '0',
      '0',
      '0',
      '2',
      '2',
      '0',
    ]);
    expect('${book['XI IPA 0 1'].rows[1][5]?.value}', '-');
  });

  test('ringkasan dari server memakai jumlah dan tanpa rincian', () {
    final data = [
      for (final (status, n) in [('hadir', 90), ('alpa', 10)])
        {...records(1).first, 'status_absensi': status, 'n': n},
    ];
    final book = Excel.decodeBytes(
      createAttendanceExcel(data, info, details: false),
    );
    expect(book.tables.keys, ['Ringkasan']);
    expect('${book['Ringkasan'].rows[2][8]?.value}', '100');
    expect('${book['Ringkasan'].rows[2][9]?.value}', '90');
  });
}
