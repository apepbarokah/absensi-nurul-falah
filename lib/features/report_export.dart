import 'package:excel/excel.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pdf;

import '../core/widgets/app_widgets.dart';
import '../core/widgets/school_logo.dart';
import 'school_api.dart';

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

/// Jam hanya bermakna bila siswa datang. Alpa mencatat jam sesi ditutup,
/// dan absensi susulan tidak tahu jam datangnya.
String arrivalClock(RowData row) =>
    row['susulan'] == null &&
        const {'hadir', 'terlambat'}.contains(row['status_absensi'])
    ? clockWib(row['jam_absen'])
    : '-';

List<String> _cells(RowData row) => [
  dateKey(toWib(row['tanggal'])),
  valueOf(row, 'siswa'),
  valueOf(row, 'kelas'),
  valueOf(row, 'mapel'),
  valueOf(row, 'guru'),
  arrivalClock(row),
  parseStatus(row['status_absensi'])?.label ?? '',
  valueOf(row, 'keterangan'),
];

/// Keterangan laporan yang tidak ada di baris absensi.
class ReportInfo {
  const ReportInfo({
    required this.from,
    required this.until,
    this.filters = '',
    this.partial = false,
    this.principal = '',
    this.homeroom = const {},
  });
  final String from;
  final String until;
  final String filters;

  /// Benar bila hanya sebagian status dipilih, sehingga persentase tidak bermakna.
  final bool partial;
  final String principal;

  /// Nama wali kelas menurut id kelas.
  final Map<String, String> homeroom;
}

List<int> _counts(List<RowData> data) => [
  for (final status in AttendanceStatus.values) countOf(data, {status}),
  countOf(data),
];
String _percent(List<RowData> data, ReportInfo info) =>
    info.partial ? '-' : '${(presence(data) * 100).round()}%';
List<List<RowData>> _groups(List<RowData> data, String key, String name) =>
    grouped(data, key).values.toList()..sort(
      (a, b) => valueOf(
        a.first,
        name,
      ).toLowerCase().compareTo(valueOf(b.first, name).toLowerCase()),
    );
final _emoji = RegExp(
  r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]',
  unicode: true,
);

/// Font laporan tidak memuat emoji, jadi emoji dilewati.
String _printable(String text) => text.replaceAll(_emoji, '').trim();

class _PdfReport {
  _PdfReport(this.info, this._logo, this._document);
  final ReportInfo info;
  final pdf.ImageProvider _logo;
  final pdf.Document _document;

  static Future<_PdfReport> create(ReportInfo info) async => _PdfReport(
    info,
    pdf.MemoryImage(
      (await rootBundle.load(schoolLogoAsset)).buffer.asUint8List(),
    ),
    pdf.Document(
      theme: pdf.ThemeData.withFont(
        base: pdf.Font.ttf(
          await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
        ),
        bold: pdf.Font.ttf(
          await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
        ),
      ),
    ),
  );

  void section(String title, String footer, List<pdf.Widget> body) =>
      _document.addPage(
        pdf.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pdf.EdgeInsets.all(36),
          maxPages: 1000,
          footer: (context) => pdf.Row(
            mainAxisAlignment: pdf.MainAxisAlignment.spaceBetween,
            children: [
              pdf.Text(
                _printable(footer),
                style: const pdf.TextStyle(fontSize: 8),
              ),
              pdf.Text(
                'Halaman ${context.pageNumber} dari ${context.pagesCount}',
                style: const pdf.TextStyle(fontSize: 8),
              ),
            ],
          ),
          build: (context) => [
            pdf.Row(
              children: [
                pdf.Image(_logo, width: 46, height: 46),
                pdf.SizedBox(width: 12),
                pdf.Column(
                  crossAxisAlignment: pdf.CrossAxisAlignment.start,
                  children: [
                    pdf.Text(
                      'MA NURUL FALAH',
                      style: pdf.TextStyle(
                        fontSize: 18,
                        fontWeight: pdf.FontWeight.bold,
                      ),
                    ),
                    pdf.Text(title),
                  ],
                ),
              ],
            ),
            pdf.Divider(),
            ...body,
          ],
        ),
      );

  pdf.Widget line(String text) => pdf.Padding(
    padding: const pdf.EdgeInsets.only(bottom: 3),
    child: pdf.Text(_printable(text), style: const pdf.TextStyle(fontSize: 10)),
  );

  pdf.Widget heading(String text) => pdf.Padding(
    padding: const pdf.EdgeInsets.only(top: 12, bottom: 5),
    child: pdf.Text(
      text,
      style: pdf.TextStyle(fontWeight: pdf.FontWeight.bold),
    ),
  );

  pdf.Widget table(
    List<String> headers,
    List<List<Object>> data,
    Map<int, double> flex, {
    Set<int> centered = const {},
  }) => pdf.TableHelper.fromTextArray(
    headers: headers,
    data: [
      for (final row in data) [for (final cell in row) _printable('$cell')],
    ],
    columnWidths: flex.map(
      (index, value) => MapEntry(index, pdf.FlexColumnWidth(value)),
    ),
    cellStyle: const pdf.TextStyle(fontSize: 8.5),
    headerStyle: pdf.TextStyle(fontSize: 8.5, fontWeight: pdf.FontWeight.bold),
    headerDecoration: const pdf.BoxDecoration(color: PdfColors.blue50),
    border: pdf.TableBorder.all(color: PdfColors.grey400, width: .5),
    cellPadding: const pdf.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    cellAlignments: {for (final index in centered) index: pdf.Alignment.center},
  );

  pdf.Widget signatures(String homeroom) => pdf.Padding(
    padding: const pdf.EdgeInsets.only(top: 16),
    child: pdf.Row(
      mainAxisAlignment: pdf.MainAxisAlignment.spaceAround,
      children: [
        for (final (role, name) in [
          ('Wali Kelas', homeroom),
          ('Kepala Sekolah', info.principal),
        ])
          pdf.Column(
            children: [
              pdf.Text(role),
              pdf.SizedBox(height: 46),
              pdf.Text(
                name.isEmpty ? '(____________________)' : _printable(name),
              ),
            ],
          ),
      ],
    ),
  );

  Future<Uint8List> save() => _document.save();
}

/// Rekap jumlah kehadiran per siswa, satu bagian untuk tiap kelas.
Future<Uint8List> createAttendancePdf(
  List<RowData> data,
  ReportInfo info,
) async {
  final report = await _PdfReport.create(info);
  for (final room in _groups(data, 'id_kelas', 'kelas')) {
    final name = valueOf(room.first, 'kelas');
    final students = _groups(room, 'id_siswa', 'siswa');
    report.section('Rekap kehadiran siswa', 'Kelas $name', [
      report.line('Kelas: $name'),
      report.line('Periode: ${_period(info.from, info.until)}'),
      if (info.filters.isNotEmpty) report.line('Filter: ${info.filters}'),
      report.line('Dicetak: ${longDate(toWib())}'),
      if (!info.partial)
        report.line('Kehadiran = (Hadir + Terlambat) ÷ total catatan.'),
      pdf.SizedBox(height: 8),
      report.table(
        const [
          'No',
          'Nama siswa',
          'NISN',
          'Hadir',
          'Terlambat',
          'Izin',
          'Sakit',
          'Alpa',
          'Total',
          'Kehadiran',
        ],
        [
          for (final (index, list) in students.indexed)
            [
              index + 1,
              valueOf(list.first, 'siswa'),
              valueOf(list.first, 'nisn'),
              ..._counts(list),
              _percent(list, info),
            ],
          ['', 'Jumlah', '', ..._counts(room), _percent(room, info)],
        ],
        const {
          0: .8,
          1: 4,
          2: 2.2,
          3: 1.2,
          4: 1.8,
          5: 1,
          6: 1.1,
          7: 1,
          8: 1.1,
          9: 1.8,
        },
        centered: const {0, 3, 4, 5, 6, 7, 8, 9},
      ),
      report.signatures(info.homeroom[valueOf(room.first, 'id_kelas')] ?? ''),
    ]);
  }
  return report.save();
}

/// Laporan satu siswa: jumlah per mata pelajaran dan daftar ketidakhadiran.
Future<Uint8List> createStudentPdf(List<RowData> data, ReportInfo info) async {
  final report = await _PdfReport.create(info);
  // Catatan terbaru menentukan kelas bila siswa pernah pindah.
  final records = [...data]
    ..sort((a, b) => (a['tanggal'] as num).compareTo(b['tanggal'] as num));
  final student = records.last;
  final absences = records
      .where((row) => row['status_absensi'] != AttendanceStatus.hadir.name)
      .toList();
  report.section('Laporan kehadiran siswa', valueOf(student, 'siswa'), [
    report.line('Nama: ${valueOf(student, 'siswa')}'),
    report.line('NISN: ${valueOf(student, 'nisn')}'),
    report.line('Kelas: ${valueOf(student, 'kelas')}'),
    report.line('Periode: ${_period(info.from, info.until)}'),
    if (info.filters.isNotEmpty) report.line('Filter: ${info.filters}'),
    report.heading('Kehadiran per mata pelajaran'),
    report.table(
      const [
        'Mata pelajaran',
        'Hadir',
        'Terlambat',
        'Izin',
        'Sakit',
        'Alpa',
        'Total',
        'Kehadiran',
      ],
      [
        for (final list in _groups(records, 'id_mapel', 'mapel'))
          [
            valueOf(list.first, 'mapel'),
            ..._counts(list),
            _percent(list, info),
          ],
        ['Jumlah', ..._counts(records), _percent(records, info)],
      ],
      const {0: 4, 1: 1.2, 2: 1.8, 3: 1, 4: 1.1, 5: 1, 6: 1.1, 7: 1.8},
      centered: const {1, 2, 3, 4, 5, 6, 7},
    ),
    if (absences.isNotEmpty) ...[
      report.heading('Terlambat dan tidak hadir'),
      report.table(
        const ['Tanggal', 'Mata pelajaran', 'Status', 'Keterangan'],
        [
          for (final row in absences)
            [
              longDate(toWib(row['tanggal'])),
              valueOf(row, 'mapel'),
              parseStatus(row['status_absensi'])?.label ?? '',
              valueOf(row, 'keterangan'),
            ],
        ],
        const {0: 1.6, 1: 2.6, 2: 1.5, 3: 4},
      ),
    ],
    report.signatures(info.homeroom[valueOf(student, 'id_kelas')] ?? ''),
  ]);
  return report.save();
}

String _period(String from, String until) => from == until
    ? longDate(DateTime.parse(from))
    : '${longDate(DateTime.parse(from))} sampai ${longDate(DateTime.parse(until))}';

/// [totals] berarti [data] sudah dihitung per siswa oleh server, tanpa rincian harian.
Uint8List createGateExcel(
  List<RowData> data, {
  required String from,
  required String until,
  bool totals = false,
}) {
  final workbook = Excel.createExcel();
  final summary = workbook['Ringkasan'];
  summary.appendRow([
    TextCellValue('Periode'),
    TextCellValue(from),
    TextCellValue(until),
  ]);
  summary.appendRow(
    const [
      'Kelas',
      'Nama siswa',
      'NISN',
      'Hadir',
      'Terlambat',
      'Izin',
      'Sakit',
      'Alpa',
      'Total terlambat (menit)',
      'Tanpa absen pulang',
    ].map(TextCellValue.new).toList(),
  );
  if (totals) {
    for (final row in data) {
      summary.appendRow([
        for (final key in const ['kelas', 'siswa', 'nisn'])
          TextCellValue(valueOf(row, key)),
        for (final key in [
          for (final status in AttendanceStatus.values) status.name,
          'menit_terlambat',
          'tanpa_pulang',
        ])
          IntCellValue((row[key] as num?)?.toInt() ?? 0),
      ]);
    }
    return _encodeGate(workbook);
  }
  for (final room in _groups(data, 'id_kelas', 'kelas')) {
    for (final list in _groups(room, 'id_siswa', 'siswa')) {
      summary.appendRow([
        for (final key in const ['kelas', 'siswa', 'nisn'])
          TextCellValue(valueOf(list.first, key)),
        for (final status in AttendanceStatus.values)
          IntCellValue(countOf(list, {status})),
        IntCellValue(
          list.fold(
            0,
            (total, row) =>
                total + ((row['menit_terlambat'] as num?)?.toInt() ?? 0),
          ),
        ),
        IntCellValue(
          list
              .where(
                (row) => row['jam_datang'] != null && row['jam_pulang'] == null,
              )
              .length,
        ),
      ]);
    }
  }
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
  return _encodeGate(workbook);
}

Uint8List _encodeGate(Excel workbook) {
  workbook.delete('Sheet1');
  final bytes = workbook.encode();
  if (bytes == null) throw StateError('Excel gagal dibuat.');
  return Uint8List.fromList(bytes);
}

const excelType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Excel menolak beberapa tanda baca dan nama lembar di atas 31 huruf.
String _sheetName(String room, int index) {
  final title = room.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').trim();
  final suffix = ' ${index + 1}';
  final prefix = title.isEmpty ? 'Kelas' : title;
  return '${prefix.substring(0, prefix.length.clamp(0, 31 - suffix.length))}$suffix';
}

/// Daftar akun baru untuk dibagikan, satu lembar per kelas.
Uint8List createAccountExcel(List<RowData> accounts) {
  final workbook = Excel.createExcel();
  final rooms = <String, List<RowData>>{};
  for (final account in accounts) {
    rooms.putIfAbsent(valueOf(account, 'kelas'), () => []).add(account);
  }
  for (final (index, name) in (rooms.keys.toList()..sort()).indexed) {
    final sheet = workbook[_sheetName(name, index)];
    sheet.appendRow(
      const [
        'Kelas',
        'Nama',
        'Username',
        'Kata sandi',
      ].map(TextCellValue.new).toList(),
    );
    final people = rooms[name]!
      ..sort((a, b) => valueOf(a, 'nama').compareTo(valueOf(b, 'nama')));
    for (final account in people) {
      sheet.appendRow([
        for (final key in const ['kelas', 'nama', 'username', 'password'])
          TextCellValue(valueOf(account, key)),
      ]);
    }
  }
  workbook.delete('Sheet1');
  final bytes = workbook.encode();
  if (bytes == null) throw StateError('Excel gagal dibuat.');
  return Uint8List.fromList(bytes);
}

/// Lembar pertama berisi ringkasan. Rincian per kelas hanya ada bila
/// [details] benar, karena data ringkas dari server tidak memuat sesi.
Uint8List createAttendanceExcel(
  List<RowData> data,
  ReportInfo info, {
  bool details = true,
}) {
  final workbook = Excel.createExcel();
  final rooms = _groups(data, 'id_kelas', 'kelas');
  final summary = workbook['Ringkasan'];
  summary.appendRow([
    TextCellValue('Periode'),
    TextCellValue(info.from),
    TextCellValue(info.until),
    if (info.filters.isNotEmpty) TextCellValue(info.filters),
  ]);
  summary.appendRow(
    const [
      'Kelas',
      'Nama siswa',
      'NISN',
      'Hadir',
      'Terlambat',
      'Izin',
      'Sakit',
      'Alpa',
      'Total',
      'Kehadiran (%)',
    ].map(TextCellValue.new).toList(),
  );
  for (final room in rooms) {
    for (final list in _groups(room, 'id_siswa', 'siswa')) {
      summary.appendRow([
        for (final key in const ['kelas', 'siswa', 'nisn'])
          TextCellValue(valueOf(list.first, key)),
        ..._counts(list).map(IntCellValue.new),
        info.partial
            ? TextCellValue('-')
            : IntCellValue((presence(list) * 100).round()),
      ]);
    }
  }
  if (details) {
    for (final (index, room) in rooms.indexed) {
      final sheet = workbook[_sheetName(valueOf(room.first, 'kelas'), index)];
      sheet.appendRow(_attendanceHeaders.map(TextCellValue.new).toList());
      for (final row in room) {
        sheet.appendRow(_cells(row).map(TextCellValue.new).toList());
      }
    }
  }
  workbook.delete('Sheet1');
  final bytes = workbook.encode();
  if (bytes == null) throw StateError('Excel gagal dibuat.');
  return Uint8List.fromList(bytes);
}
