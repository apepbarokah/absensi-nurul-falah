import 'dart:typed_data';

import 'package:excel/excel.dart';

import 'school_api.dart';
import 'student_import.dart' show importLimit;

const scheduleColumns = [
  'hari',
  'jam_mulai',
  'jam_selesai',
  'kelas',
  'mapel',
  'guru',
  'tanggal',
];

/// Pilihan nama per ID untuk tiap kolom, misalnya `{'kelas': {'k1': 'X IPA'}}`.
typedef ScheduleNames = Map<String, Map<String, String>>;

String _normal(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll(RegExp("['’`]"), '')
    .replaceAll(RegExp(r'\s+'), ' ');

String _two(Object value) => '$value'.padLeft(2, '0');

/// Menerima 07:30, 7.30, 07:30:00, dan angka Excel. Excel menyimpan 07.30
/// sebagai 7.3, dan sel jam tanpa format sebagai pecahan hari.
String? scheduleTime(String text) {
  final day = text.startsWith('0.') ? double.tryParse(text) : null;
  if (day != null && text.length > 4) {
    final minutes = (day * 24 * 60).round();
    return '${_two(minutes ~/ 60)}:${_two(minutes % 60)}';
  }
  final match = RegExp(r'^(\d{1,2})(?:([:.])(\d{1,2})(?::\d{2}(?:\.0+)?)?)?$')
      .firstMatch(text);
  if (match == null) return null;
  final digits = match[3] ?? '00';
  if (match[2] == ':' && digits.length == 1) return null;
  final minute = digits.padRight(2, '0');
  if (int.parse(match[1]!) > 23 || int.parse(minute) > 59) return null;
  return '${_two(match[1]!)}:$minute';
}

String? _date(String text) {
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[T ].*)?$').firstMatch(text);
  final local = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(text);
  final parts = iso != null
      ? [iso[1]!, iso[2]!, iso[3]!]
      : local != null
      ? [local[3]!, local[2]!, local[1]!]
      : null;
  if (parts == null) return null;
  final key = '${parts[0]}-${_two(parts[1])}-${_two(parts[2])}';
  final parsed = DateTime.tryParse('${key}T00:00:00Z');
  return parsed != null && dateKey(parsed) == key ? key : null;
}

int? _day(String text) {
  final name = _normal(text).replaceFirst(RegExp(r'\.0$'), '');
  final index = weekdays.indexWhere((day) => day.toLowerCase() == name);
  final day = index >= 0 ? index : int.tryParse(name);
  return day != null && day >= 1 && day <= 6 ? day : null;
}

/// Membaca baris Excel menjadi data jadwal. Kelas, mapel, dan guru boleh diisi
/// nama atau ID. Nomor baris ikut dikirim agar pesan server menunjuk berkas.
List<RowData> scheduleEntries(List<List<String>> lines, ScheduleNames names) {
  final headers = [
    for (final cell in lines.firstOrNull ?? const <String>[])
      cell.trim().toLowerCase(),
  ];
  while (headers.isNotEmpty && headers.last.isEmpty) {
    headers.removeLast();
  }
  if (scheduleColumns.take(6).any((key) => !headers.contains(key)) ||
      headers.toSet().length != headers.length) {
    throw const FormatException('Gunakan header dari Excel jadwal.');
  }
  final byName = {
    for (final MapEntry(:key, :value) in names.entries)
      key: <String, List<String>>{
        for (final name in value.values.map(_normal).toSet())
          name: [
            for (final item in value.entries)
              if (_normal(item.value) == name) item.key,
          ],
      },
  };
  final entries = <RowData>[];
  for (final (index, line) in lines.indexed.skip(1)) {
    String cell(String key) {
      final at = headers.indexOf(key);
      return at < 0 || at >= line.length ? '' : line[at].trim();
    }

    if (scheduleColumns.every((key) => cell(key).isEmpty)) continue;
    final row = index + 1;
    Never fail(String text) => throw FormatException('Baris $row: $text');
    String pick(String key, String label) {
      final text = cell(key);
      if (text.isEmpty) fail('isi $label.');
      if (names[key]!.containsKey(text)) return text;
      final matches = byName[key]![_normal(text)] ?? const [];
      if (matches.isEmpty) fail('$label "$text" tidak ditemukan.');
      if (matches.length > 1) {
        fail('ada beberapa $label bernama "$text". Isi dengan ID.');
      }
      return matches.single;
    }

    final dated = cell('tanggal');
    final date = dated.isEmpty ? null : _date(dated);
    if (dated.isNotEmpty && date == null) {
      fail('tanggal "$dated" tidak valid. Contoh: 25/12/2026.');
    }
    final day = date == null ? _day(cell('hari')) : null;
    if (date == null && day == null) {
      fail('isi hari Senin sampai Sabtu.');
    }
    final start = scheduleTime(cell('jam_mulai'));
    final end = scheduleTime(cell('jam_selesai'));
    if (start == null || end == null) {
      fail('isi jam dengan format 07:00.');
    }
    if (start.compareTo(end) >= 0) {
      fail('jam selesai harus setelah jam mulai.');
    }
    entries.add({
      'baris': row,
      if (date != null) 'tanggal_jadwal': date else 'hari': '$day',
      'jam_mulai': start,
      'jam_selesai': end,
      'id_kelas': pick('kelas', 'kelas'),
      'id_mapel': pick('mapel', 'mata pelajaran'),
      'id_guru': pick('guru', 'guru'),
    });
  }
  if (entries.isEmpty || entries.length > importLimit) {
    throw const FormatException(
      'Masukkan 1 hingga $importLimit jadwal per berkas.',
    );
  }
  return entries;
}

/// Jadwal saat ini dalam bentuk yang dapat diimpor kembali. Tanpa jadwal,
/// berkas ini menjadi template kosong.
Uint8List createScheduleExcel(List<RowData> schedules, ScheduleNames names) {
  final workbook = Excel.createExcel();
  final sheet = workbook['Jadwal'];
  sheet.appendRow(scheduleColumns.map(TextCellValue.new).toList());
  String label(String key, String id) {
    final options = names[key]!;
    final name = options[id];
    if (name == null) return id;
    final same = options.values.where((e) => _normal(e) == _normal(name));
    return same.length == 1 ? name : id;
  }

  for (final row in schedules) {
    sheet.appendRow(
      [
        weekdays[int.tryParse(valueOf(row, 'hari'))?.clamp(0, 6) ?? 0],
        valueOf(row, 'jam_mulai'),
        valueOf(row, 'jam_selesai'),
        label('kelas', valueOf(row, 'id_kelas')),
        label('mapel', valueOf(row, 'id_mapel')),
        label('guru', valueOf(row, 'id_guru')),
        valueOf(row, 'tanggal_jadwal').split('-').reversed.join('/'),
      ].map(TextCellValue.new).toList(),
    );
  }
  final reference = workbook['Referensi'];
  reference.appendRow(
    const ['Kolom', 'Nama', 'ID'].map(TextCellValue.new).toList(),
  );
  for (final MapEntry(:key, :value) in names.entries) {
    for (final item in value.entries) {
      reference.appendRow(
        [key, item.value, item.key].map(TextCellValue.new).toList(),
      );
    }
  }
  workbook.delete('Sheet1');
  final bytes = workbook.encode();
  if (bytes == null) throw StateError('Excel gagal dibuat.');
  return Uint8List.fromList(bytes);
}
