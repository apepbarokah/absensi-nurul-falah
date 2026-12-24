import 'package:material_ui/material_ui.dart';

const schoolLogoAsset = 'assets/branding/logo-nurul-falah.jpg';

class SchoolLogo extends StatelessWidget {
  const SchoolLogo({super.key, this.size = 36});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .14),
    child: Image.asset(
      schoolLogoAsset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticLabel: 'Logo MA Nurul Falah',
    ),
  );
}

/// Logo dalam lingkaran putih, untuk latar biru.
class LogoBadge extends StatelessWidget {
  const LogoBadge({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: Color(0xFFF7F7F7), // Sama dengan latar berkas logo.
      shape: BoxShape.circle,
    ),
    child: SchoolLogo(size: size * .72),
  );
}
