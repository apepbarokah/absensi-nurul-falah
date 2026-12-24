import 'package:excel/excel.dart';

import 'student_import.dart' show importLimit;

/// Pilihan nama per ID untuk tiap kolom, misalnya `{'kelas': {'k1': 'X IPA'}}`.
typedef ImportNames = Map<String, Map<String, String>>;

String normalName(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll(RegExp("['’`]"), '')
    .replaceAll(RegExp(r'\s+'), ' ');

/// Isi lembar sebagai teks. Excel hanya menyimpan 15 angka pertama dari sebuah
/// bilangan, jadi NIP yang tersimpan sebagai angka sudah rusak dan ditolak.
List<List<String>> sheetLines(Sheet? sheet) => [
  for (final (index, line) in (sheet?.rows ?? const <List<Data?>>[]).indexed)
    [
      for (final cell in line)
        switch (cell?.value) {
          IntCellValue(:final value) when value.abs() >= 1e15 => throw _tooLong(
            index,
          ),
          DoubleCellValue(:final value) when value.abs() >= 1e15 =>
            throw _tooLong(index),
          final value => value?.toString() ?? '',
        },
    ],
];

FormatException _tooLong(int index) => FormatException(
  'Baris ${index + 1}: angka terlalu panjang sehingga diubah oleh Excel. '
  'Ubah format kolomnya menjadi Teks, lalu ketik ulang.',
);

/// Satu baris berkas. Nomor barisnya sama dengan yang terlihat di Excel.
class ImportRow {
  const ImportRow(this.number, this._cells, this._names);
  final int number;
  final Map<String, String> _cells;
  final ImportNames _names;

  String operator [](String key) => _cells[key] ?? '';
  Never fail(String text) => throw FormatException('Baris $number: $text');

  /// Mengubah nama atau ID di kolom [key] menjadi ID.
  String pick(String key, String label, {String? from, bool required = true}) {
    final text = this[key];
    if (text.isEmpty) return required ? fail('isi $label.') : '';
    final options = _names[from ?? key]!;
    if (options.containsKey(text)) return text;
    final matches = [
      for (final item in options.entries)
        if (normalName(item.value) == normalName(text)) item.key,
    ];
    if (matches.isEmpty) fail('$label "$text" tidak ditemukan.');
    if (matches.length > 1) {
      fail('ada beberapa $label bernama "$text". Isi dengan ID.');
    }
    return matches.single;
  }
}

/// Membaca tabel berjudul kolom. Baris kosong dilewati.
List<ImportRow> importRows(
  List<List<String>> lines, {
  required List<String> columns,
  required Set<String> optional,
  required ImportNames names,
  required String noun,
}) {
  final headers = [
    for (final cell in lines.firstOrNull ?? const <String>[])
      cell.trim().toLowerCase(),
  ];
  while (headers.isNotEmpty && headers.last.isEmpty) {
    headers.removeLast();
  }
  if (columns.any((key) => !optional.contains(key) && !headers.contains(key)) ||
      headers.toSet().length != headers.length) {
    throw FormatException('Gunakan header dari Excel $noun.');
  }
  final result = <ImportRow>[];
  for (final (index, line) in lines.indexed.skip(1)) {
    final cells = {
      for (final (at, key) in headers.indexed)
        if (columns.contains(key) && at < line.length) key: line[at].trim(),
    };
    if (cells.values.every((value) => value.isEmpty)) continue;
    result.add(ImportRow(index + 1, cells, names));
  }
  if (result.isEmpty || result.length > importLimit) {
    throw FormatException('Masukkan 1 hingga $importLimit $noun per berkas.');
  }
  return result;
}

/// Lembar berisi pilihan nama dan ID, sebagai contekan saat mengisi.
void addReference(Excel workbook, ImportNames names) {
  final sheet = workbook['Referensi'];
  sheet.appendRow(
    const ['Kolom', 'Nama', 'ID'].map(TextCellValue.new).toList(),
  );
  for (final MapEntry(:key, :value) in names.entries) {
    for (final item in value.entries) {
      sheet.appendRow(
        [key, item.value, item.key].map(TextCellValue.new).toList(),
      );
    }
  }
}
