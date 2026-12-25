import 'package:absensi_nurul_falah/core/app_theme.dart';
import 'package:absensi_nurul_falah/features/monitor_screen.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeApi implements SchoolApi {
  @override
  Future<RowData> call(String name, [RowData data = const {}]) async => {
    'libur': null,
    'rows': [
      for (final (status, room) in [
        ('kosong', 'X IPA'),
        ('selesai', 'XI IPS'),
        ('nanti', 'XII IPA'),
      ])
        {
          'kelas': room,
          'mapel': 'Matematika',
          'guru': 'Guru dengan nama lengkap yang cukup panjang, S.Pd.',
          'jam_mulai': '07:00',
          'jam_selesai': '08:30',
          'status': status,
          'hadir': 20,
          'jumlah': 25,
        },
    ],
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Pelajaran tanpa absensi dapat disaring', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MonitorScreen(api: _FakeApi()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('20 dari 25 hadir'), findsOneWidget);
    expect(find.text('XI IPS · Matematika'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('hitung-kosong')));
    await tester.pumpAndSettle();
    expect(find.text('X IPA · Matematika'), findsOneWidget);
    expect(find.text('XI IPS · Matematika'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('Ringkasan pelajaran untuk beranda', () {
    expect(lessonSummary(null), isNull);
    expect(lessonSummary({'jumlah': 0}), 'Tidak ada pelajaran hari ini');
    expect(
      lessonSummary({'jumlah': 8, 'kosong': 2, 'belum_dibuka': 1}),
      '8 pelajaran hari ini · 2 tanpa absensi · 1 belum dibuka',
    );
    expect(
      lessonSummary({'jumlah': 8, 'kosong': 0, 'belum_dibuka': 0}),
      '8 pelajaran hari ini, tidak ada yang terlewat',
    );
  });
}
