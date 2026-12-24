import 'school_api.dart';

const importLimit = 500;

/// Membaca baris Excel menjadi data siswa. Kelas boleh diisi nama atau ID.
/// Excel membuang angka nol di depan NISN, jadi dilengkapi lagi ke 10 angka.
List<RowData> studentEntries(
  List<List<String>> lines,
  List<String> fields,
  Set<String> optional,
  Map<String, String> classes,
) {
  if (lines.isEmpty) {
    throw const FormatException('Berkas tidak memiliki tabel.');
  }
  final headers = [for (final cell in lines.first) cell.trim().toLowerCase()];
  while (headers.isNotEmpty && headers.last.isEmpty) {
    headers.removeLast();
  }
  if (fields.any((key) => !optional.contains(key) && !headers.contains(key)) ||
      headers.toSet().length != headers.length) {
    throw const FormatException('Gunakan header dari template siswa.');
  }
  String normal(String text) =>
      text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  final byName = <String, List<String>>{};
  for (final room in classes.entries) {
    byName.putIfAbsent(normal(room.value), () => []).add(room.key);
  }
  final entries = <RowData>[];
  for (final (index, line) in lines.indexed.skip(1)) {
    final entry = <String, dynamic>{
      for (final key in fields)
        key: headers.contains(key) && headers.indexOf(key) < line.length
            ? line[headers.indexOf(key)].trim()
            : '',
    };
    if (entry.values.every((value) => value == '')) continue;
    final nisn = (entry['nisn'] as String).replaceFirst(RegExp(r'\.0$'), '');
    entry['nisn'] = RegExp(r'^\d{7,9}$').hasMatch(nisn)
        ? nisn.padLeft(10, '0')
        : nisn;
    entry['jenis_kelamin'] = (entry['jenis_kelamin'] as String).toUpperCase();
    final room = entry['id_kelas'] as String;
    if (!classes.containsKey(room)) {
      final matches = byName[normal(room)] ?? const [];
      if (matches.length != 1) {
        throw FormatException(
          matches.isEmpty
              ? 'Kelas "$room" pada baris ${index + 1} tidak ditemukan.'
              : 'Ada beberapa kelas bernama "$room". Isi dengan ID kelas.',
        );
      }
      entry['id_kelas'] = matches.single;
    }
    entries.add(entry);
  }
  if (entries.isEmpty || entries.length > importLimit) {
    throw const FormatException(
      'Masukkan 1 hingga $importLimit siswa per berkas.',
    );
  }
  return entries;
}
