import 'dart:typed_data';

import 'package:excel/excel.dart';

import 'import_table.dart';
import 'school_api.dart';

const scheduleColumns = [
  'hari',
  'jam_mulai',
  'jam_selesai',
  'kelas',
  'mapel',
  'guru',
  'tanggal',
];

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
  final name = normalName(text).replaceFirst(RegExp(r'\.0$'), '');
  final index = weekdays.indexWhere((day) => day.toLowerCase() == name);
  final day = index >= 0 ? index : int.tryParse(name);
  return day != null && day >= 1 && day <= 6 ? day : null;
}

/// Membaca baris Excel menjadi data jadwal. Kelas, mapel, dan guru boleh diisi
/// nama atau ID. Nomor baris ikut dikirim agar pesan server menunjuk berkas.
List<RowData> scheduleEntries(List<List<String>> lines, ImportNames names) => [
  for (final row in importRows(
    lines,
    columns: scheduleColumns,
    optional: const {'tanggal'},
    names: names,
    noun: 'jadwal',
  ))
    _entry(row),
];

RowData _entry(ImportRow row) {
  final dated = row['tanggal'];
  final date = dated.isEmpty ? null : _date(dated);
  if (dated.isNotEmpty && date == null) {
    row.fail('tanggal "$dated" tidak valid. Contoh: 25/12/2026.');
  }
  final day = date == null ? _day(row['hari']) : null;
  if (date == null && day == null) row.fail('isi hari Senin sampai Sabtu.');
  final start = scheduleTime(row['jam_mulai']);
  final end = scheduleTime(row['jam_selesai']);
  if (start == null || end == null) row.fail('isi jam dengan format 07:00.');
  if (start.compareTo(end) >= 0) {
    row.fail('jam selesai harus setelah jam mulai.');
  }
  return {
    'baris': row.number,
    if (date != null) 'tanggal_jadwal': date else 'hari': '$day',
    'jam_mulai': start,
    'jam_selesai': end,
    'id_kelas': row.pick('kelas', 'kelas'),
    'id_mapel': row.pick('mapel', 'mata pelajaran'),
    'id_guru': row.pick('guru', 'guru'),
  };
}

/// Jadwal saat ini dalam bentuk yang dapat diimpor kembali. Tanpa jadwal,
/// berkas ini menjadi template kosong.
Uint8List createScheduleExcel(List<RowData> schedules, ImportNames names) {
  final workbook = Excel.createExcel();
  final sheet = workbook['Jadwal'];
  sheet.appendRow(scheduleColumns.map(TextCellValue.new).toList());
  String label(String key, String id) {
    final options = names[key]!;
    final name = options[id];
    if (name == null) return id;
    final same = options.values.where((e) => normalName(e) == normalName(name));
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
  addReference(workbook, names);
  workbook.delete('Sheet1');
  final bytes = workbook.encode();
  if (bytes == null) throw StateError('Excel gagal dibuat.');
  return Uint8List.fromList(bytes);
}
