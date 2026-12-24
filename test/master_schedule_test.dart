import 'package:absensi_nurul_falah/features/master_screen.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Api implements SchoolApi {
  int left = 2;
  final deleted = <Object?>[];

  @override
  Future<RowData> call(String name, [RowData data = const {}]) async {
    if (name == 'kosongkanJadwal') {
      final total = left;
      if (data['jumlah'] != null) {
        deleted.add(data['jumlah']);
        left = 0;
      }
      return {'jumlah': total};
    }
    return {
      'rows': [
        if (data['jenis'] == 'jadwal')
          for (var i = 0; i < left; i++)
            {
              'id': 'j$i',
              'hari': 1,
              'jam_mulai': '07:0$i',
              'jam_selesai': '08:0$i',
            },
      ],
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Kosongkan jadwal menunggu persetujuan', (tester) async {
    final api = _Api();
    await tester.binding.setSurfaceSize(const Size(360, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MasterScreen(api: api, kind: 'jadwal'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lainnya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kosongkan jadwal'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus 2 jadwal semua kelas?'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(api.deleted, isEmpty);

    await tester.tap(find.text('Lainnya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kosongkan jadwal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus 2 jadwal'));
    await tester.pumpAndSettle();
    expect(api.deleted, [2]);
    expect(find.text('Tidak ada data.'), findsOneWidget);
  });
}
