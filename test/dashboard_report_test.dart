import 'package:absensi_nurul_falah/auth_service.dart';
import 'package:absensi_nurul_falah/core/app_theme.dart';
import 'package:absensi_nurul_falah/features/charts.dart';
import 'package:absensi_nurul_falah/features/dashboard_screen.dart';
import 'package:absensi_nurul_falah/features/report_screen.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeApi implements SchoolApi {
  static final _today = DateTime.now().millisecondsSinceEpoch;
  static final _records = [
    for (final (index, status) in ['hadir', 'hadir', 'izin', 'alpa'].indexed)
      {
        'id': 'r$index',
        'id_sesi': 's1',
        'id_siswa': 'a$index',
        'siswa': 'Siswa $index',
        'nisn': '00$index',
        'kelas': 'XI IPA',
        'mapel': 'Matematika',
        'guru': 'Bu Rani',
        'tanggal': _today,
        'jam_absen': _today,
        'status_absensi': status,
        'keterangan': '',
      },
  ];

  @override
  Future<RowData> call(String name, [RowData data = const {}]) async =>
      switch (name) {
        'berandaData' => {
          'totals': [28, 8, 6, 0, 4, 2, 1, 10, 8],
          'sessions': <RowData>[],
        },
        'ringkasanAbsensi' => {'rows': _records, 'siswa': _records},
        'rekapAbsensi' => {'rows': _records},
        _ => {'kelas': <RowData>[], 'mapel': <RowData>[]},
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Account _account(AppRole role) =>
    Account('u', role, const {'username': 'uji', 'nama': 'Penguji'});

Future<void> _show(WidgetTester tester, Widget child) async {
  await tester.binding.setSurfaceSize(const Size(360, 3000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Beranda berpindah bagian lewat tab tanpa panel lipat', (
    tester,
  ) async {
    await _show(
      tester,
      DashboardScreen(
        api: _FakeApi(),
        account: _account(AppRole.kepalaSekolah),
        open: (_) {},
      ),
    );
    expect(find.byType(ExpansionTile), findsNothing);
    expect(find.text('Kehadiran bulan ini'), findsOneWidget);
    await tester.tap(find.text('Grafik'));
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceCharts), findsOneWidget);
    expect(find.text('Tren kehadiran'), findsOneWidget);
    await tester.tap(find.text('Siswa'));
    await tester.pumpAndSettle();
    expect(find.text('Kelompok tingkat kehadiran'), findsOneWidget);
    expect(find.text('Siswa 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Rekap memakai lembar filter dan tab statistik', (tester) async {
    await _show(
      tester,
      ReportScreen(api: _FakeApi(), account: _account(AppRole.admin)),
    );
    expect(find.text('Ekspor PDF'), findsOneWidget);
    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    expect(find.text('Urutkan siswa'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Alpa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();
    expect(find.text('Filter (1)'), findsOneWidget);
    await tester.tap(find.text('Statistik'));
    await tester.pumpAndSettle();
    expect(find.text('Distribusi status'), findsOneWidget);
    expect(find.text('50%'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
