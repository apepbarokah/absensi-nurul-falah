import 'package:absensi_nurul_falah/auth_service.dart';
import 'package:absensi_nurul_falah/core/app_theme.dart';
import 'package:absensi_nurul_falah/features/attendance_screen.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Api implements SchoolApi {
  RowData? opened;

  @override
  Future<RowData> call(String name, [RowData data = const {}]) async {
    switch (name) {
      case 'jadwalSaya':
        return {
          'rows': [
            {
              'id': 'j1',
              'hari': toWib().weekday % 7,
              'jam_mulai': '00:00',
              'jam_selesai': '23:59',
              'mapel': 'Matematika',
              'kelas': 'XI IPA',
            },
          ],
        };
      case 'sesiSaya':
        return {'rows': <RowData>[]};
      case 'buatSesi':
        opened = data;
        return {'id_sesi': 's1'};
      case 'daftarHadir':
        final now = DateTime.now().millisecondsSinceEpoch;
        return {
          'session': {
            'uid_guru': 'u',
            'mapel': 'Matematika',
            'kelas': 'XI IPA',
            'guru': 'Bu Rani',
            'status_sesi': 'aktif',
            'mode_absensi': 'manual',
            'jam_dibuka': now,
            'jam_ditutup': now + 3600000,
          },
          'rows': [
            {'id_siswa': 'a', 'siswa': 'Alya Putri', 'nisn': '001'},
            {
              'id_siswa': 'b',
              'siswa': 'Bagas Pratama',
              'nisn': '002',
              'status_absensi': 'hadir',
            },
          ],
        };
    }
    return {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Guru memilih pelajaran sekali ketuk lalu menyaring daftar', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 2000);
    addTearDown(tester.view.reset);
    final api = _Api();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: TeacherScreen(
            api: api,
            account: const Account('u', AppRole.guru, {'nama': 'Bu Rani'}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Pelajaran yang sedang berlangsung sudah terpilih.
    expect(find.text('XI IPA · Berlangsung'), findsOneWidget);
    await tester.tap(find.text('30 mnt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Absen manual'));
    await tester.pumpAndSettle();
    expect(api.opened!['id_jadwal'], 'j1');
    expect(api.opened!['durasi'], 30);
    expect(api.opened!['mode'], 'manual');

    expect(find.text('1 dari 2 siswa sudah tercatat'), findsOneWidget);
    await tester.tap(find.text('Belum 1'));
    await tester.pumpAndSettle();
    expect(find.text('Alya Putri'), findsOneWidget);
    expect(find.text('Bagas Pratama'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
