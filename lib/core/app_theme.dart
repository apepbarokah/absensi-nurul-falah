import 'package:material_ui/material_ui.dart';

import 'widgets/motion.dart';

/// Teks bawaan seperti pemilih tanggal dan jam selalu berbahasa Indonesia,
/// apa pun bahasa perangkatnya.
const appLocale = Locale('id');

/// Warna dasar tampilan. Biru untuk kepala halaman, hitam untuk tombol utama.
abstract final class Brand {
  static const blue = Color(0xFF2F55D4);
  static const blueMid = Color(0xFF4F72E0);
  static const blueSoft = Color(0xFFE6ECFC);
  static const blueInk = Color(0xFF2340A0);
  static const ink = Color(0xFF17181C);
  static const muted = Color(0xFF5B6270);
  static const page = Color(0xFFF2F3F7);
  static const line = Color(0xFFD9DDE6);
  static const shadow = Color(0x1A1B2A55);
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Brand.blue).copyWith(
    primary: Brand.blue,
    primaryContainer: Brand.blueSoft,
    onPrimaryContainer: Brand.blueInk,
    surface: Colors.white,
    onSurface: Brand.ink,
    onSurfaceVariant: Brand.muted,
    outlineVariant: Brand.line,
  );
  const stadium = StadiumBorder();
  const label = TextStyle(fontWeight: FontWeight.w700, fontSize: 14);
  // Isi tombol mengecil sedikit saat ditekan.
  ButtonStyle press(ButtonStyle style) =>
      style.copyWith(foregroundBuilder: pressedContent);
  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
  final theme = ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Brand.page,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final platform in TargetPlatform.values)
          platform: const FadeForwardsPageTransitionsBuilder(),
      },
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Brand.blue,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Brand.blueSoft,
      indicatorShape: stadium,
      height: 64,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? Brand.blue
              : Brand.muted,
          size: 22,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? Brand.blue
              : Brand.muted,
        ),
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shadowColor: Brand.shadow,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: field(const Color(0xFF868E9E)),
      enabledBorder: field(const Color(0xFF868E9E)),
      focusedBorder: field(Brand.blue, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: press(
        FilledButton.styleFrom(
          backgroundColor: Brand.ink,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          shape: stadium,
          textStyle: label,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: press(
        OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Brand.ink,
          side: const BorderSide(color: Brand.line),
          minimumSize: const Size(48, 48),
          shape: stadium,
          textStyle: label,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: press(
        TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: stadium,
          textStyle: label,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: press(IconButton.styleFrom(minimumSize: const Size(48, 48))),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: Brand.blueSoft,
      side: const BorderSide(color: Brand.line),
      shape: stadium,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
  return theme.copyWith(
    textTheme: theme.textTheme.copyWith(
      headlineSmall: theme.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -.4,
      ),
      titleMedium: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
