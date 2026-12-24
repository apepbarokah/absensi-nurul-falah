import 'package:absensi_nurul_falah/app_shell.dart';
import 'package:absensi_nurul_falah/auth_service.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:absensi_nurul_falah/login_screen.dart';
import 'package:absensi_nurul_falah/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  final timeout = DateTime.now().add(const Duration(seconds: 20));
  do {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  } while (DateTime.now().isBefore(timeout));
  expect(finder, findsWidgets);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('Server demo: empat peran, guard, notifikasi dan profil', (
    tester,
  ) async {
    final config = await backendConfig();
    final supabase = await Supabase.initialize(
      url: config.url,
      publishableKey: config.key,
    );
    final auth = AuthService(supabase.client);
    await auth.authChanges.first; // Tunggu pemulihan sesi lama selesai.
    await auth.signOut();

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 768);
    tester.view.padding = const FakeViewPadding();
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MyApp(auth: auth));

    Future<void> signIn(
      String username, {
      String password = 'ujiSandi123',
    }) async {
      await waitFor(tester, find.byType(LoginScreen));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Username'),
        username,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kata sandi'),
        password,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    }

    GoRouter router() =>
        GoRouter.of(tester.element(find.byType(AppShell).last));

    await signIn('admin', password: 'salah');
    await waitFor(
      tester,
      find.textContaining('Username atau kata sandi salah'),
    );

    for (final (username, name, role, expectedMenu, summary) in [
      ('admin', 'Pak Arif', 'admin', 'Data Master', 'Data sekolah'),
      ('guru', 'Bu Rani', 'guru', 'Absensi QR', 'Kehadiran sesi terakhir'),
      (
        'siswa',
        'Bagas Pratama',
        'siswa',
        'Pindai QR',
        'Status kehadiran hari ini',
      ),
      ('kepsek', 'Bu Dewi', 'kepala_sekolah', 'Rekap', 'Kehadiran hari ini'),
    ]) {
      await signIn(username);
      await waitFor(tester, find.text('Halo, $name'));
      expect(find.text(summary), findsWidgets);
      debugPrint('Beranda $name terbuka.');
      expect(
        router().routeInformationProvider.value.uri.path,
        '/$role/beranda',
      );
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(
        tester
            .widgetList<NavigationDestination>(
              find.byType(NavigationDestination),
            )
            .map((item) => item.label),
        contains(expectedMenu),
      );

      if (role == 'admin') {
        // Tombol kembali naik satu tingkat, tidak langsung keluar.
        router().go('/admin/data-master/siswa');
        await tester.pumpAndSettle();
        for (final path in ['/admin/data-master', '/admin/beranda']) {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(router().routeInformationProvider.value.uri.path, path);
        }
        await tester.binding.handlePopRoute();
        await waitFor(tester, find.textContaining('sekali lagi'));

        router().go('/siswa/scan-qr');
        await tester.pumpAndSettle();
        expect(
          router().routeInformationProvider.value.uri.path,
          '/admin/beranda',
        );
        await expectLater(
          auth.api.call('jadwalSaya'),
          throwsA(
            isA<SchoolError>().having(
              (error) => error.code,
              'kode',
              'permission-denied',
            ),
          ),
        );
        tester.view.physicalSize = const Size(1366, 900);
        await tester.pumpAndSettle();
        expect(find.byType(NavigationBar), findsOneWidget);
        await tester.tap(find.text('Data Master'));
        await waitFor(tester, find.text('Mata Pelajaran'));
        router().go('/admin/data-master/jadwal');
        await waitFor(tester, find.text('Lihat kisi mingguan'));
        tester.view.physicalSize = const Size(360, 768);
        await tester.pumpAndSettle();

        router().go('/admin/notifikasi');
        await waitFor(tester, find.text('Notifikasi kedua'));
        debugPrint('Daftar notifikasi terbuka.');
        expect(find.text('Notifikasi privat guru'), findsNothing);
        final unread = find.byWidgetPredicate(
          (widget) => widget is Badge && widget.isLabelVisible,
        );
        await waitFor(tester, unread);
        final count = int.parse(
          (tester.widget<Badge>(unread.first).label! as Text).data!,
        );
        await tester.tap(find.text('Notifikasi kedua'));
        await waitFor(tester, find.text('${count - 1}'));
        debugPrint('Badge notifikasi berkurang.');
        final markAll = find.ancestor(
          of: find.text('Tandai semua dibaca'),
          matching: find.byWidgetPredicate(
            (widget) => widget is TextButton && widget.onPressed != null,
          ),
        );
        await waitFor(tester, markAll);
        await tester.tap(markAll);
        await waitFor(tester, find.text('Semua notifikasi ditandai dibaca.'));
      }

      router().go('/$role/profil');
      await tester.pumpAndSettle();
      if (role == 'guru' || role == 'siswa') {
        await waitFor(tester, find.text('XI IPA'));
      }
      if (role == 'siswa') {
        final change = find.text('Ganti kata sandi');
        await waitFor(tester, change);
        await tester.ensureVisible(change);
        await tester.pumpAndSettle();
        await tester.tap(change);
        await waitFor(tester, find.byType(AlertDialog));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Kata sandi lama'),
          'ujiSandi123',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Kata sandi baru'),
          'sandiBaru123',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Konfirmasi kata sandi baru'),
          'sandiBaru123',
        );
        final save = find.widgetWithText(FilledButton, 'Simpan');
        await tester.ensureVisible(save);
        await tester.tap(save);
        await waitFor(tester, find.text('Kata sandi berhasil diganti.'));
        await auth.changePassword('sandiBaru123', 'ujiSandi123');
      }
      final signOut = find.text('Keluar');
      await waitFor(tester, signOut);
      await tester.ensureVisible(signOut);
      await tester.pumpAndSettle();
      await tester.tap(signOut);
      await waitFor(tester, find.text('Keluar dari akun?'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
      await waitFor(tester, find.byType(LoginScreen));
      expect(tester.takeException(), isNull);
    }

    await signIn('nonaktif');
    await waitFor(
      tester,
      find.text('Akun Anda dinonaktifkan. Hubungi admin sekolah.'),
    );
    expect(find.byType(AppShell), findsNothing);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Keluar'));
    await waitFor(tester, find.byType(LoginScreen));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
