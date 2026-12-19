import 'package:absensi_nurul_falah/app_shell.dart';
import 'package:absensi_nurul_falah/auth_service.dart';
import 'package:absensi_nurul_falah/core/app_theme.dart';
import 'package:absensi_nurul_falah/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

void main() {
  test('Peran hanya dapat membuka tujuan miliknya', () {
    for (final role in AppRole.values) {
      for (final other in AppRole.values) {
        expect(
          canOpenDestination(role, [other.code, 'beranda']),
          role == other,
        );
      }
      for (final destination in destinationsFor(role)) {
        expect(canOpenDestination(role, [role.code, destination.path]), isTrue);
      }
      expect(canOpenDestination(role, [role.code, 'tidak-ada']), isFalse);
    }
    expect(
      canOpenDestination(AppRole.admin, ['admin', 'data-master', 'akun']),
      isTrue,
    );
    expect(
      canOpenDestination(AppRole.admin, ['admin', 'profil', 'akun']),
      isFalse,
    );
    expect(AppRole.parse('kepala_sekolah'), AppRole.kepalaSekolah);
    expect(AppRole.parse('peran-tidak-dikenal'), isNull);
  });

  for (final width in [360.0, 1366.0]) {
    testWidgets('Login di lebar ${width.toInt()} px', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var submitted = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: LoginScreen(
            signIn: (username, password) async {
              submitted = true;
              expect(username, 'uji');
              expect(password, ' sandi asli ');
              throw const AuthException(
                'Invalid login credentials',
                code: 'invalid_credentials',
              );
            },
          ),
        ),
      );

      expect(
        find.text('Sistem informasi absensi siswa berbasis QR.'),
        width >= 800 ? findsOneWidget : findsNothing,
      );
      final submit = find.widgetWithText(FilledButton, 'Masuk');
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Masukkan username.'), findsOneWidget);
      expect(submitted, isFalse);

      await tester.tap(find.byTooltip('Lihat kata sandi'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Sembunyikan kata sandi'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Username'),
        'uji',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kata sandi'),
        ' sandi asli ',
      );
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(submitted, isTrue);
      expect(
        find.text(
          'Username atau kata sandi salah. Periksa lagi atau hubungi admin.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
