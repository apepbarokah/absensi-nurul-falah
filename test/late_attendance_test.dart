import 'package:absensi_nurul_falah/core/app_theme.dart';
import 'package:absensi_nurul_falah/features/late_attendance_screen.dart';
import 'package:absensi_nurul_falah/features/monitor_screen.dart';
import 'package:absensi_nurul_falah/features/report_export.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _lesson = {
  'id_jadwal': 'j1',
  'tanggal': '2026-12-24',
  'kelas': 'X IPA',
  'mapel': 'Matematika',
  'guru': 'Bu Rani',
  'jam_mulai': '07:00',
  'jam_selesai': '08:30',
  'status': 'kosong',
};

class _FakeApi implements SchoolApi {
  RowData? saved;

  @override
  Future<RowData> call(String name, [RowData data = const {}]) async {
    switch (name) {
      case 'simpanSusulan':
        saved = data;
        return {};
      case 'siapkanSusulan':
        return {
          ..._lesson,
          'rows': [
            for (final id in ['a', 'b', 'c'])
              {
                'id_siswa': id,
                'siswa': 'Siswa $id',
                'nisn': '001$id',
                'status': id == 'c' ? 'sakit' : null,
                'keterangan': id == 'c' ? 'Demam' : null,
              },
          ],
        };
    }
    final open = saved == null;
    return {
      'terlewat': [if (open) _lesson],
      'rows': [if (open) _lesson],
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _show(WidgetTester tester, Widget screen) async {
  await tester.binding.setSurfaceSize(const Size(360, 1200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: screen));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Guru mengisi satu kelas untuk pelajaran terlewat', (
    tester,
  ) async {
    final api = _FakeApi();
    await _show(tester, MissedLessonsScreen(api: api));
    await tester.tap(find.text('X IPA · Matematika'));
    await tester.pumpAndSettle();
    expect(find.text('2 siswa belum diisi'), findsOneWidget);
    expect(find.text('Demam'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Izin').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tandai sisanya Hadir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan absensi 3 siswa'));
    await tester.pumpAndSettle();
    expect(find.text('Isi keterangan Izin untuk Siswa a.'), findsOneWidget);
    expect(api.saved, isNull);

    await tester.enterText(find.byType(TextFormField).first, 'Acara');
    await tester.tap(find.text('Simpan absensi 3 siswa'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(api.saved!['id_jadwal'], 'j1');
    expect(api.saved!['rows'], [
      {'id_siswa': 'a', 'status': 'izin', 'keterangan': 'Acara'},
      {'id_siswa': 'b', 'status': 'hadir'},
      {'id_siswa': 'c', 'status': 'sakit', 'keterangan': 'Demam'},
    ]);
    expect(find.text('Tidak ada absensi yang terlewat.'), findsOneWidget);
  });

  testWidgets('Isian yang belum disimpan tidak hilang tanpa peringatan', (
    tester,
  ) async {
    await _show(tester, MissedLessonsScreen(api: _FakeApi()));
    await tester.tap(find.text('X IPA · Matematika'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tandai sisanya Hadir'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Buang isian?'), findsOneWidget);
    await tester.tap(find.text('Lanjut mengisi'));
    await tester.pumpAndSettle();
    expect(find.text('Simpan absensi 3 siswa'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buang'));
    await tester.pumpAndSettle();
    expect(find.text('Absensi terlewat'), findsOneWidget);
  });

  testWidgets('Hanya admin yang mengisi dari pantauan', (tester) async {
    for (final admin in [false, true]) {
      await _show(
        tester,
        MonitorScreen(key: ValueKey(admin), api: _FakeApi(), admin: admin),
      );
      await tester.tap(find.text('X IPA · Matematika'));
      await tester.pumpAndSettle();
      expect(
        find.text('Absensi susulan'),
        admin ? findsOneWidget : findsNothing,
      );
    }
  });

  test('Absensi susulan tidak menampilkan jam datang', () {
    final row = {'status_absensi': 'hadir', 'jam_absen': 1798156800000};
    expect(arrivalClock(row), isNot('-'));
    expect(arrivalClock({...row, 'susulan': 'Bu Rani'}), '-');
  });
}
