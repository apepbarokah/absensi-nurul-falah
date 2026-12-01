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
