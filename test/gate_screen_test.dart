import 'package:absensi_nurul_falah/core/app_theme.dart';
import 'package:absensi_nurul_falah/core/widgets/responsive_data.dart';
import 'package:absensi_nurul_falah/features/attendance_screen.dart';
import 'package:absensi_nurul_falah/features/gate_screen.dart';
import 'package:absensi_nurul_falah/features/holiday_screen.dart';
import 'package:absensi_nurul_falah/features/report_export.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _settings = {
  'datang_mulai': '06:00',
  'datang_batas': '07:00',
  'datang_tutup': '09:00',
  'pulang_mulai': '14:00',
  'pulang_tutup': '15:00',
  'hari_aktif': [1, 2, 3, 4, 5, 6],
};
final _arrived = DateTime.utc(2026, 12, 21, 0, 10).millisecondsSinceEpoch;

class _FakeApi implements SchoolApi {
  _FakeApi({this.leave = false, this.holiday});
  final String? holiday;
  final bool leave;
  final calls = <(String, RowData)>[];

  @override
  Future<RowData> call(String name, [RowData data = const {}]) async {
    calls.add((name, data));
    return switch (name) {
      'tokenGerbang' => {'token': 'token-uji', 'refreshAfterMs': 5000},
      'pindaiGerbang' => {
        'gerbang': 'datang',
        'status': 'terlambat',
        'menit_terlambat': 10,
        'waktu': _arrived,
      },
      'hariLibur' => {
        'rows': [
          {
            'dari': '2026-12-21',
            'sampai': '2027-01-02',
            'nama': 'Libur semester',
          },
        ],
      },
      'simpanLibur' => {
        'alpa': data['hapus_alpa'] == true ? 0 : 28,
        'dihapus': data['hapus_alpa'] == true ? 28 : 0,
      },
      'rekapGerbang' => {
        'pengaturan': _settings,
        'libur': holiday,
        'rows': [
          {
            'tanggal': '2026-12-21',
            'id_siswa': 'a',
            'siswa': 'Alya Putri',
            'nisn': '9900000001',
            'id_kelas': 'x-ipa',
            'kelas': 'X IPA',
            'status_absensi': 'terlambat',
            'jam_datang': _arrived,
            'menit_terlambat': 10,
            'keterangan': '',
          },
          {
            'tanggal': '2026-12-21',
            'id_siswa': 'b',
            'siswa': 'Bagas Pratama',
            if (leave) 'status_absensi': 'izin',
            if (leave) 'keterangan': 'Acara keluarga',
            'nisn': '9900000002',
            'id_kelas': 'x-ipa',
            'kelas': 'X IPA',
          },
        ],
      },
      'simpanGerbang' => {
        'ok': true,
        'sesi_diubah': data['status'] == 'izin' ? 2 : 0,
        if (leave) 'sesi_dibatalkan': 3,
      },
      'simpanIzin' => {'hari': 3, 'dilewati': 0},
      _ => {'ok': true},
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _show(WidgetTester tester, Widget child, double width) async {
  await tester.binding.setSurfaceSize(Size(width, 2600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      locale: appLocale,
      supportedLocales: const [appLocale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildAppTheme(),
      home: Scaffold(body: child),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  for (final width in [360.0, 1366.0]) {
    testWidgets('Admin melihat QR dan daftar di lebar ${width.toInt()} px', (
      tester,
    ) async {
      final api = _FakeApi();
      await _show(tester, GateScreen(api: api, admin: true), width);
      final qr = tester.widget<QrDisplay>(find.byType(QrDisplay));
      expect(qr.data, contains('"token":"token-uji"'));
      expect(find.text('Alya Putri'), findsOneWidget);
      expect(find.textContaining('Datang 07.10 (telat 10 menit)'), findsOne);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('hitung-terlambat')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Ubah catatan Bagas Pratama'));
      await tester.pumpAndSettle();
      expect(find.text('Jam datang'), findsOneWidget);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      final saved = api.calls.firstWhere((call) => call.$1 == 'simpanGerbang');
      expect(saved.$2['id_siswa'], 'b');
      expect(saved.$2['status'], 'datang');
      await tester.tap(find.text('Atur jam'));
      await tester.pumpAndSettle();
      expect(find.text('Batas tepat waktu'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Izin beberapa hari dicatat sekaligus', (tester) async {
    final api = _FakeApi();
    await _show(tester, GateScreen(api: api, admin: true), 360);
    await tester.tap(find.byTooltip('Ubah catatan Bagas Pratama'));
    await tester.pumpAndSettle();
    expect(find.text('Sampai tanggal'), findsNothing);
    await tester.tap(find.text('Datang').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sakit').last);
    await tester.pumpAndSettle();
    expect(find.text('Sampai tanggal'), findsOneWidget);
    await tester.tap(find.byTooltip('Pilih tanggal akhir'));
    await tester.pumpAndSettle();
    // Bulan berikutnya bila hari ini akhir bulan.
    final now = toWib();
    final last = DateTime(now.year, now.month, now.day + 2);
    if (last.month != now.month) {
      await tester.tap(find.byTooltip('Bulan berikutnya'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('${last.day}').last);
    await tester.tap(
      find.text(
        MaterialLocalizations.of(tester.element(find.byType(DatePickerDialog)))
            .okButtonLabel,
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Tifus');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    final saved = api.calls.firstWhere((call) => call.$1 == 'simpanIzin').$2;
    expect(saved, {
      'id_siswa': 'b',
      'dari': dateKey(now),
      'sampai': dateKey(last),
      'status': 'sakit',
      'keterangan': 'Tifus',
    });
    expect(find.text('Sakit dicatat untuk 3 hari sekolah.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Kepala sekolah hanya melihat rekap', (tester) async {
    final api = _FakeApi();
    await _show(tester, GateScreen(api: api, admin: false), 800);
    expect(find.text('Alya Putri'), findsOneWidget);
    expect(find.text('Atur jam'), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(api.calls.any((call) => call.$1 == 'tokenGerbang'), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Kode gerbang langsung tercatat', (tester) async {
    final api = _FakeApi();
    await _show(tester, StudentScanner(api: api, onHistory: () {}), 400);
    await tester.enterText(
      find.byType(TextField),
      '{"gerbang":"datang","token":"token-uji"}',
    );
    await tester.tap(find.text('Periksa kode demo'));
    await tester.pumpAndSettle();
    expect(find.text('Absen datang berhasil: Terlambat'), findsOneWidget);
    expect(find.textContaining('Terlambat 10 menit'), findsOneWidget);
    expect(api.calls.single.$1, 'pindaiGerbang');
  });

  testWidgets('Kartu siswa menampilkan jam datang', (tester) async {
    await _show(
      tester,
      GateStudentCard(
        data: {
          'pengaturan': _settings,
          'hari_ini': {
            'status_absensi': 'terlambat',
            'jam_datang': _arrived,
            'menit_terlambat': 10,
          },
        },
        onScan: () {},
      ),
      400,
    );
    expect(find.text('Datang 07.10 · Pulang —'), findsOneWidget);
    expect(find.text('Terlambat 10 menit'), findsOneWidget);
  });

  testWidgets('Izin susulan memberi tahu jumlah pelajaran yang berubah', (
    tester,
  ) async {
    final api = _FakeApi();
    await _show(tester, GateScreen(api: api, admin: true), 800);
    await tester.tap(find.byTooltip('Ubah catatan Bagas Pratama'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Datang').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Izin').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Alpa otomatis'), findsOneWidget);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Alpa pada 2 pelajaran'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Menghapus izin memperingatkan pelajaran yang ikut batal', (
    tester,
  ) async {
    final api = _FakeApi(leave: true);
    await _show(tester, GateScreen(api: api, admin: true), 360);
    await tester.tap(find.byTooltip('Ubah catatan Bagas Pratama'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ikut dibatalkan'), findsNothing);
    await tester.tap(find.text('Izin').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus catatan').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('ikut dibatalkan'), findsOneWidget);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Izin pada 3 pelajaran'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Hari libur menutup QR dan tombol Alpa', (tester) async {
    final api = _FakeApi(holiday: 'Hari Raya Natal');
    await _show(tester, GateScreen(api: api, admin: true), 360);
    expect(find.text('Hari ini libur: Hari Raya Natal'), findsOneWidget);
    expect(find.text('QR Datang'), findsNothing);
    expect(find.textContaining('tersisa Alpa'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Tambah libur menawarkan penghapusan Alpa yang telanjur ada', (
    tester,
  ) async {
    final api = _FakeApi();
    await _show(tester, HolidayScreen(api: api), 360);
    expect(find.text('21/12/2026 – 02/01/2027'), findsOneWidget);
    await tester.tap(find.text('Tambah libur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Isi nama libur.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' Natal ');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus 28 Alpa'));
    await tester.pumpAndSettle();
    final saves = api.calls.where((call) => call.$1 == 'simpanLibur').toList();
    expect(saves.map((call) => call.$2['hapus_alpa']), [null, true]);
    expect(saves.first.$2['nama'], 'Natal');
    expect(find.textContaining('28 Alpa gerbang dihapus'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pemilih tanggal dan jam berbahasa Indonesia', (tester) async {
    await _show(tester, HolidayScreen(api: _FakeApi()), 360);
    await tester.tap(find.text('Tambah libur'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.calendar_today_outlined));
    await tester.pumpAndSettle();
    final now = toWib();
    expect(find.text('${months[now.month - 1]} ${now.year}'), findsWidgets);
    expect(find.text('Simpan'), findsWidgets);
    expect(find.text('Save'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());

    await _show(tester, GateScreen(api: _FakeApi(), admin: true), 360);
    await tester.tap(find.text('Atur jam'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('06.00'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsNothing);
    expect(find.text('Batal'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('Ringkasan gerbang untuk beranda', () {
    expect(
      gateSummary({
        'hari_sekolah': false,
        'libur': 'Natal',
        'siswa': 30,
        'belum': 30,
      }),
      'Hari ini libur: Natal',
    );
    expect(gateSummary(null), isNull);
    expect(
      gateSummary({
        'hari_sekolah': true,
        'siswa': 30,
        'datang': 25,
        'terlambat': 3,
        'izin': 2,
        'alpa': 0,
        'belum': 3,
      }),
      '25 dari 30 siswa datang · 3 terlambat · 2 izin/sakit · 3 belum tercatat',
    );
    expect(
      gateSummary({'hari_sekolah': false, 'siswa': 30, 'belum': 30}),
      'Hari ini bukan hari sekolah',
    );
  });

  test('Periode ekspor gerbang mengikuti semester', () {
    String range(String period, DateTime now) {
      final (from, until) = gatePeriod(period, now);
      return '${dateKey(from)} ${dateKey(until)}';
    }

    final december = DateTime.utc(2026, 12, 25, 23);
    final january = DateTime.utc(2027, 1, 5);
    expect(range('Bulan ini', december), '2026-12-01 2026-12-25');
    expect(range('Semester ini', december), '2026-07-01 2026-12-25');
    expect(range('Semester lalu', december), '2026-01-01 2026-06-30');
    expect(range('Semester ini', january), '2027-01-01 2027-01-05');
    expect(range('Semester lalu', january), '2026-07-01 2026-12-31');
  });

  testWidgets('Ekspor semester lalu meminta ringkasan per siswa', (
    tester,
  ) async {
    final api = _FakeApi();
    await _show(tester, GateScreen(api: api, admin: true), 360);
    await tester.tap(find.text('Ekspor Excel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Semester lalu'));
    await tester.pumpAndSettle();
    expect(api.calls.last.$2['ringkas'], true);
    expect(find.text('Belum ada catatan pada rentang ini.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('Excel gerbang satu semester berisi jumlah per siswa', () {
    final book = Excel.decodeBytes(
      createGateExcel(
        [
          {
            'kelas': 'X IPA',
            'siswa': 'Alya Putri',
            'nisn': '0012345678',
            'hadir': 90,
            'terlambat': 5,
            'izin': 2,
            'sakit': 1,
            'alpa': 3,
            'menit_terlambat': 47,
            'tanpa_pulang': 4,
          },
        ],
        from: '2026-07-01',
        until: '2026-12-25',
        totals: true,
      ),
    );
    expect(book.tables.keys, ['Ringkasan']);
    expect(
      book['Ringkasan'].rows[2].map((cell) => '${cell?.value}').join('|'),
      'X IPA|Alya Putri|0012345678|90|5|2|1|3|47|4',
    );
  });

  test('Excel gerbang dapat dibuat', () async {
    final data = rows(await _FakeApi().call('rekapGerbang'));
    final bytes = createGateExcel(
      data,
      from: '2026-12-21',
      until: '2026-12-21',
    );
    final book = Excel.decodeBytes(bytes);
    expect(book.tables.keys, ['Ringkasan', 'Absensi gerbang']);
    expect(book['Ringkasan'].rows[2].map((cell) => '${cell?.value}').toList(), [
      'X IPA',
      'Alya Putri',
      '9900000001',
      '0',
      '1',
      '0',
      '0',
      '0',
      '10',
      '1',
    ]);
  });
}
