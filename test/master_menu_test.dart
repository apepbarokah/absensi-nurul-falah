import 'package:absensi_nurul_falah/core/app_theme.dart';
import 'package:absensi_nurul_falah/features/master_menu.dart';
import 'package:absensi_nurul_falah/features/master_screen.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Api implements SchoolApi {
  @override
  Future<RowData> call(String name, [RowData data = const {}]) async => {
    'rows': switch (data['jenis']) {
      'siswa' => [
        {
          'id': 's1',
          'nisn': '9000000001',
          'nama_siswa': 'Alya Putri',
          'id_kelas': 'x',
          'status_siswa': 'aktif',
          'status_akun': 'aktif',
        },
      ],
      'kelas' => [
        {'id': 'x', 'nama_kelas': 'X IPA'},
      ],
      _ => <RowData>[],
    },
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _show(WidgetTester tester, Widget child, double width) async {
  // Daftar memilih bentuk kartu atau tabel dari lebar layar.
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1600);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [360.0, 1100.0]) {
    testWidgets('Menu Data Master berkelompok di lebar ${width.toInt()} px', (
      tester,
    ) async {
      final opened = <String>[];
      await _show(tester, MasterMenu(api: _Api(), open: opened.add), width);
      for (final title in ['Orang', 'Akademik', 'Tahun ajaran baru']) {
        expect(find.text(title), findsOneWidget);
      }
      await tester.tap(find.text('Mata Pelajaran'));
      await tester.tap(find.text('Akun'));
      expect(opened, ['mata-pelajaran', 'akun']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Daftar siswa ringkas dengan tindakan lain terkumpul', (
    tester,
  ) async {
    final opened = <String>[];
    await _show(
      tester,
      MasterScreen(api: _Api(), kind: 'siswa', onSwitch: opened.add),
      360,
    );
    expect(find.text('X IPA · NISN 9000000001'), findsOneWidget);
    expect(find.text('1 siswa'), findsOneWidget);
    expect(find.text('Impor Excel'), findsNothing);
    await tester.tap(find.text('Lainnya'));
    await tester.pumpAndSettle();
    for (final action in ['Impor Excel', 'Unduh template', 'Naik kelas']) {
      expect(find.text(action), findsOneWidget);
    }
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Guru'));
    expect(opened, ['guru']);
    await tester.tap(find.text('Alya Putri'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
