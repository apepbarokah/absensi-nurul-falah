import 'dart:typed_data';

import 'package:excel/excel.dart';

import 'import_table.dart';
import 'school_api.dart';

const teacherColumns = [
  'nip',
  'nama_guru',
  'mapel_utama',
  'mapel_kedua',
  'wali_kelas',
  'no_hp',
];

/// Membaca baris Excel menjadi data guru. Mapel dan kelas boleh nama atau ID.
List<RowData> teacherEntries(List<List<String>> lines, ImportNames names) {
  final seen = <String, int>{};
  return [
    for (final row in importRows(
      lines,
      columns: teacherColumns,
      optional: const {'mapel_kedua', 'wali_kelas', 'no_hp'},
      names: names,
      noun: 'guru',
    ))
      _entry(row, seen),
  ];
}

RowData _entry(ImportRow row, Map<String, int> seen) {
  final nip = row['nip'].replaceFirst(RegExp(r'\.0$'), '');
  if (nip.isEmpty) row.fail('isi NIP.');
  final first = seen.putIfAbsent(nip, () => row.number);
  if (first != row.number) row.fail('NIP sama dengan baris $first.');
  if (row['nama_guru'].isEmpty) row.fail('isi nama guru.');
  final phone = row['no_hp'].replaceFirst(RegExp(r'\.0$'), '');
  return {
    'baris': row.number,
    'nip': nip,
    'nama_guru': row['nama_guru'],
    // Excel membuang angka nol di depan nomor HP.
    'no_hp': RegExp(r'^8\d{8,11}$').hasMatch(phone) ? '0$phone' : phone,
    'id_mapel_1': row.pick(
      'mapel_utama',
      'mata pelajaran utama',
      from: 'mapel',
    ),
    'id_mapel_2': row.pick(
      'mapel_kedua',
      'mata pelajaran kedua',
      from: 'mapel',
      required: false,
    ),
    'wali_kelas_id_kelas': row.pick(
      'wali_kelas',
      'kelas',
      from: 'kelas',
      required: false,
    ),
  };
}

/// Kolom NIP dan nomor HP diformat sebagai teks agar angkanya tidak diubah.
Uint8List createTeacherTemplate(ImportNames names) {
  final workbook = Excel.createExcel();
  final sheet = workbook['Guru'];
  sheet.appendRow(teacherColumns.map(TextCellValue.new).toList());
  final text = CellStyle(numberFormat: NumFormat.standard_49);
  for (var row = 1; row <= 200; row++) {
    for (final column in ['nip', 'no_hp']) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(
          columnIndex: teacherColumns.indexOf(column),
          rowIndex: row,
        ),
        null,
        cellStyle: text,
      );
    }
  }
  addReference(workbook, names);
  workbook.delete('Sheet1');
  final bytes = workbook.encode();
  if (bytes == null) throw StateError('Excel gagal dibuat.');
  return Uint8List.fromList(bytes);
}
