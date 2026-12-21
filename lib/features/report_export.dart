import 'package:excel/excel.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pdf;

import 'school_api.dart';
import '../core/widgets/school_logo.dart';

const _attendanceHeaders = [
  'Tanggal',
  'Nama siswa',
  'Kelas',
  'Mata pelajaran',
  'Guru',
  'Jam absen',
  'Status',
  'Keterangan',
];
List<String> _cells(RowData row) => [
  dateKey(toWib(row['tanggal'])),
  valueOf(row, 'siswa'),
  valueOf(row, 'kelas'),
  valueOf(row, 'mapel'),
  valueOf(row, 'guru'),
  clockWib(row['jam_absen']),
  parseStatus(row['status_absensi'])?.label ?? '',
  valueOf(row, 'keterangan'),
];
Future<Uint8List> createAttendancePdf(
  List<RowData> data, {
  required String from,
  required String until,
  String? student,
}) async {
  final logo = pdf.MemoryImage(
    (await rootBundle.load(schoolLogoAsset)).buffer.asUint8List(),
  );
  final document = pdf.Document();
  document.addPage(
    pdf.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      maxPages: 120,
      build: (context) => [
        pdf.Row(
          children: [
            pdf.Image(logo, width: 50, height: 50),
            pdf.SizedBox(width: 12),
            pdf.Column(
              crossAxisAlignment: pdf.CrossAxisAlignment.start,
              children: [
                pdf.Text(
                  'MA NURUL FALAH',
                  style: pdf.TextStyle(
                    fontSize: 22,
                    fontWeight: pdf.FontWeight.bold,
                  ),
                ),
                pdf.Text(
                  student == null
                      ? 'Rekap kehadiran siswa'
                      : 'Laporan rapor - $student',
                ),
              ],
            ),
          ],
        ),
        pdf.Text(
          'Periode $from sampai $until WIB | Dicetak ${dateKey(toWib())}',
        ),
        pdf.SizedBox(height: 12),
        pdf.TableHelper.fromTextArray(
          headers: _attendanceHeaders,
          data: data.map(_cells).toList(),
          cellStyle: const pdf.TextStyle(fontSize: 8),
          headerStyle: pdf.TextStyle(
            fontSize: 8,
            fontWeight: pdf.FontWeight.bold,
          ),
        ),
        pdf.SizedBox(height: 14),
        pdf.Text(
          'Total ${data.length} catatan | Kehadiran ${(presence(data) * 100).round()}%',
        ),
        pdf.SizedBox(height: 18),
        pdf.Row(
          mainAxisAlignment: pdf.MainAxisAlignment.spaceAround,
          children: [
            pdf.Column(
              children: [
                pdf.Text('Wali Kelas'),
                pdf.SizedBox(height: 42),
                pdf.Text('(____________________)'),
              ],
            ),
            pdf.Column(
              children: [
                pdf.Text('Kepala Sekolah'),
                pdf.SizedBox(height: 42),
                pdf.Text('(____________________)'),
              ],
            ),
          ],
        ),
      ],
    ),
  );
  return document.save();
}

Uint8List createGateExcel(
  List<RowData> data, {
  required String from,
  required String until,
}) {
  final workbook = Excel.createExcel();
  final sheet = workbook['Absensi gerbang'];
  sheet.appendRow([
    TextCellValue('Periode'),
    TextCellValue(from),
    TextCellValue(until),
  ]);
  sheet.appendRow(
    const [
      'Tanggal',
      'Nama siswa',
      'NISN',
      'Kelas',
      'Status',
      'Jam datang',
      'Jam pulang',
      'Terlambat (menit)',
      'Keterangan',
    ].map(TextCellValue.new).toList(),
  );
  for (final row in data) {
    sheet.appendRow([
      TextCellValue(valueOf(row, 'tanggal')),
      TextCellValue(valueOf(row, 'siswa')),
      TextCellValue(valueOf(row, 'nisn')),
      TextCellValue(valueOf(row, 'kelas')),
      TextCellValue(
        parseStatus(row['status_absensi'])?.label ?? 'Tanpa catatan',
      ),
      TextCellValue(clockWib(row['jam_datang'])),
      TextCellValue(clockWib(row['jam_pulang'])),
      IntCellValue((row['menit_terlambat'] as num?)?.toInt() ?? 0),
      TextCellValue(valueOf(row, 'keterangan')),
    ]);
  }
  workbook.delete('Sheet1');
  final bytes = workbook.encode();
  if (bytes == null) throw StateError('Excel gagal dibuat.');
  return Uint8List.fromList(bytes);
}

Uint8List createAttendanceExcel(
  List<RowData> data, {
  required String from,
  required String until,
}) {
  final workbook = Excel.createExcel();
  var sheetIndex = 0;
  for (final entry in grouped(data, 'kelas').entries) {
    final title = entry.key.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').trim();
    final suffix = ' ${++sheetIndex}';
    final prefix = title.isEmpty ? 'Kelas' : title;
    final sheetName =
        '${prefix.substring(0, prefix.length.clamp(0, 31 - suffix.length))}$suffix';
    final sheet = workbook[sheetName];
    sheet.appendRow([
      TextCellValue('Periode'),
      TextCellValue(from),
      TextCellValue(until),
    ]);
    sheet.appendRow(_attendanceHeaders.map(TextCellValue.new).toList());
    for (final row in entry.value) {
      sheet.appendRow(_cells(row).map(TextCellValue.new).toList());
    }
    sheet.appendRow([
      TextCellValue('Jumlah catatan'),
      IntCellValue(entry.value.length),
    ]);
  }
  workbook.delete('Sheet1');
  final bytes = workbook.encode();
  if (bytes == null) throw StateError('Excel gagal dibuat.');
  return Uint8List.fromList(bytes);
}
