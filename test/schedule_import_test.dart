import 'package:absensi_nurul_falah/features/schedule_import.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

const names = {
  'kelas': {'k1': 'X IPA', 'k2': 'X IPS'},
  'mapel': {'m1': 'Fikih'},
  'guru': {'g1': 'Bu Rani', 'g2': 'Pak Ali', 'g3': 'pak  ali'},
};

List<Map<String, dynamic>> read(List<List<String>> lines) =>
    scheduleEntries([scheduleColumns, ...lines], names);

void main() {
  test('Jam dari Excel dibaca dalam berbagai bentuk', () {
    for (final (text, time) in [
      ('07:30', '07:30'),
      ('7.30', '07:30'),
      ('7.3', '07:30'),
      ('7.05', '07:05'),
      ('07:30:00', '07:30'),
      ('7', '07:00'),
      ('7.0', '07:00'),
      ('0.3125', '07:30'),
      ('0.2916666667', '07:00'),
      ('24:00', null),
      ('7:3', null),
      ('07:60', null),
      ('pagi', null),
      ('', null),
    ]) {
      expect(scheduleTime(text), time, reason: text);
    }
  });

  test('Impor jadwal menerima nama, ID, hari, dan tanggal', () {
    expect(
      read([
        ["Jum'at", '7.30', '08:15', ' x  ipa', 'fikih', 'bu rani', ''],
        List.filled(7, ''),
        ['', '07:00', '08:00', 'k2', 'm1', 'g2', '5/1/2027'],
      ]),
      [
        {
          'baris': 2,
          'hari': '5',
          'jam_mulai': '07:30',
          'jam_selesai': '08:15',
          'id_kelas': 'k1',
          'id_mapel': 'm1',
          'id_guru': 'g1',
        },
        {
          'baris': 4,
          'tanggal_jadwal': '2027-01-05',
          'jam_mulai': '07:00',
          'jam_selesai': '08:00',
          'id_kelas': 'k2',
          'id_mapel': 'm1',
          'id_guru': 'g2',
        },
      ],
    );
  });

  test('Impor jadwal menunjuk baris yang salah', () {
    const good = ['Senin', '07:00', '08:00', 'X IPA', 'Fikih', 'Bu Rani', ''];
    for (final (at, value, text) in [
      (0, 'Minggu', 'Senin sampai Sabtu'),
      (1, '9:00', 'setelah jam mulai'),
      (2, 'siang', 'format 07:00'),
      (3, 'XII', 'kelas "XII" tidak ditemukan'),
      (4, '', 'isi mata pelajaran'),
      (5, 'Pak Ali', 'beberapa guru'),
      (6, '31/02/2027', 'tidak valid'),
    ]) {
      expect(
        () => read([
          good,
          [...good]..[at] = value,
        ]),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'pesan',
            allOf(startsWith('Baris 3: '), contains(text)),
          ),
        ),
      );
    }
    expect(() => read([]), throwsFormatException);
    expect(() => read(List.filled(501, good)), throwsFormatException);
    expect(() => scheduleEntries([], names), throwsFormatException);
  });

  test('Excel jadwal dapat diimpor kembali', () {
    final book = Excel.decodeBytes(
      createScheduleExcel([
        {
          'hari': 1,
          'jam_mulai': '07:00',
          'jam_selesai': '08:00',
          'id_kelas': 'k1',
          'id_mapel': 'm1',
          'id_guru': 'g2',
        },
        {
          'hari': 0,
          'tanggal_jadwal': '2027-01-03',
          'jam_mulai': '09:00',
          'jam_selesai': '10:00',
          'id_kelas': 'k2',
          'id_mapel': 'm1',
          'id_guru': 'g1',
        },
      ], names),
    );
    expect(book.tables.keys, ['Jadwal', 'Referensi']);
    final entries = scheduleEntries([
      for (final line in book['Jadwal'].rows)
        [for (final cell in line) cell?.value?.toString() ?? ''],
    ], names);
    expect(entries.map((e) => e['id_guru']), ['g2', 'g1']);
    expect(entries.map((e) => e['id_kelas']), ['k1', 'k2']);
    expect(entries.first['hari'], '1');
    expect(entries.last['tanggal_jadwal'], '2027-01-03');
  });
}
