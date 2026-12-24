import 'package:absensi_nurul_falah/features/account_batch_screen.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Server membuat akun, tetapi jawaban kiriman kedua hilang di jalan.
class _Api implements SchoolApi {
  final linked = <String>{};
  final sizes = <int>[];

  @override
  Future<RowData> call(String name, [RowData data = const {}]) async {
    if (name == 'buatAkunMassal') {
      final accounts = data['akun'] as List;
      sizes.add(accounts.length);
      final lost = sizes.length == 2;
      final replies = [
        for (final account in accounts)
          if (account['profil'] == 's0')
            {'profil': 's0', 'ok': false, 'pesan': 'Username sudah digunakan.'}
          else
            {'profil': account['profil'], 'ok': true},
      ];
      linked.addAll([
        for (final reply in replies)
          if (reply['ok'] == true) reply['profil'] as String,
      ]);
      if (lost) throw const SchoolError('unavailable');
      return {'hasil': replies};
    }
    return {
      'rows': data['jenis'] == 'kelas'
          ? [
              {'id': 'k', 'nama_kelas': 'X IPA'},
            ]
          : [
              for (var i = 0; i < 45; i++)
                {
                  'id': 's$i',
                  'nisn': '${1000000000 + i}',
                  'nama_siswa': 'Siswa $i',
                  'id_kelas': 'k',
                  if (linked.contains('s$i')) 'uid': 'u$i',
                },
            ],
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Akun yang jadi saat jaringan putus tetap dapat diunduh', (
    tester,
  ) async {
    final api = _Api();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => AccountBatchScreen(api: api),
              ),
            ),
            child: const Text('Buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    Future<void> create(int count) async {
      await tester.tap(find.text('Buat $count akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buat akun'));
      await tester.pumpAndSettle();
    }

    await create(45);
    // 19 dari kiriman pertama dan 20 yang jawabannya hilang.
    expect(find.text('39 akun baru'), findsOneWidget);
    expect(find.textContaining('Username sudah digunakan'), findsOneWidget);

    await create(6);
    expect(api.sizes, [20, 20, 6]);
    expect(find.text('44 akun baru'), findsOneWidget);
    expect(find.text('Buat 1 akun'), findsOneWidget);

    // Keluar sebelum mengunduh harus dikonfirmasi.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Kata sandi belum diunduh'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('44 akun baru'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tetap keluar'));
    await tester.pumpAndSettle();
    expect(find.text('Buka'), findsOneWidget);
  });
}
