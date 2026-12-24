import 'package:absensi_nurul_falah/core/app_theme.dart';
import 'package:absensi_nurul_falah/core/widgets/motion.dart';
import 'package:absensi_nurul_falah/core/widgets/school_logo.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Kembali tidak langsung menutup aplikasi', (tester) async {
    var exits = 0;
    var handled = true;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') exits++;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: ExitGuard(onBack: () => handled, child: const Scaffold()),
      ),
    );
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pump();
    }

    // Masih di dalam menu: hanya berpindah.
    await back();
    expect(find.textContaining('sekali lagi'), findsNothing);
    handled = false;
    await back();
    expect(find.textContaining('sekali lagi'), findsOneWidget);
    expect(exits, 0);
    await back();
    expect(exits, 1);
  });

  testWidgets('Pembuka aplikasi selesai lalu memperlihatkan isi', (
    tester,
  ) async {
    await tester.pumpWidget(
      const LaunchReveal(
        child: MaterialApp(home: Scaffold(body: Text('Isi aplikasi'))),
      ),
    );
    expect(find.byType(LogoBadge), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(LogoBadge), findsNothing);
    expect(find.text('Isi aplikasi'), findsOneWidget);
  });
}
