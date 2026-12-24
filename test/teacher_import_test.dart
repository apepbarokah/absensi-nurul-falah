import 'package:absensi_nurul_falah/features/import_table.dart';
import 'package:absensi_nurul_falah/features/teacher_import.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

const names = {
  'kelas': {'k1': 'X IPA'},
  'mapel': {'m1': 'Fikih', 'm2': "Al-Qur'an Hadis"},
};

List<Map<String, dynamic>> read(List<List<String>> lines) =>
    teacherEntries([teacherColumns, ...lines], names);

Matcher fails(String text) => throwsA(
  isA<FormatException>().having((e) => e.message, 'pesan', contains(text)),
);

void main() {
  test('Impor guru menerima nama mapel, wali kelas, dan nomor HP', () {
    expect(
      read([
        [
          '198501012010011001',
          'Bu Rani',
          'fikih',
          'Al-Quran Hadis',
          'x ipa',
          '81234567890',
        ],
        ['12345', 'Pak Ali', 'm1', '', '', ''],
      ]),
      [
        {
          'baris': 2,
          'nip': '198501012010011001',
          'nama_guru': 'Bu Rani',
          'no_hp': '081234567890',
          'id_mapel_1': 'm1',
          'id_mapel_2': 'm2',
          'wali_kelas_id_kelas': 'k1',
        },
        {
          'baris': 3,
          'nip': '12345',
          'nama_guru': 'Pak Ali',
          'no_hp': '',
          'id_mapel_1': 'm1',
          'id_mapel_2': '',
          'wali_kelas_id_kelas': '',
        },
      ],
    );
  });

  test('Impor guru menunjuk baris yang salah', () {
    const good = ['1', 'Bu Rani', 'Fikih', '', '', ''];
    expect(() => read([good, good]), fails('Baris 3: NIP sama dengan baris 2'));
    for (final (at, value, text) in [
      (0, '', 'isi NIP'),
      (1, '', 'isi nama guru'),
      (2, '', 'isi mata pelajaran utama'),
      (3, 'Kimia', 'mata pelajaran kedua "Kimia" tidak ditemukan'),
      (4, 'XII', 'kelas "XII" tidak ditemukan'),
    ]) {
      expect(
        () => read([
          [...good]..[at] = value,
        ]),
        fails('Baris 2: $text'),
      );
    }
  });

  test('Template guru kosong, berformat teks, dan dapat diisi', () {
    final book = Excel.decodeBytes(createTeacherTemplate(names));
    expect(book.tables.keys, ['Guru', 'Referensi']);
    final sheet = book['Guru'];
    expect(() => teacherEntries(sheetLines(sheet), names), fails('1 hingga'));
    final cell = sheet.cell(CellIndex.indexByString('A2'));
    expect(cell.cellStyle?.numberFormat, NumFormat.standard_49);
  });

  test('NIP panjang yang tersimpan sebagai angka ditolak', () {
    final sheet = Excel.createExcel()['Sheet1'];
    sheet.appendRow([TextCellValue('nip')]);
    sheet.appendRow([const IntCellValue(123456789012345)]);
    expect(sheetLines(sheet).last, ['123456789012345']);
    sheet.appendRow([const IntCellValue(198501012010011000)]);
    expect(() => sheetLines(sheet), fails('Baris 3: angka terlalu panjang'));
  });
}
