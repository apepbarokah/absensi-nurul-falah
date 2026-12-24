import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'app_widgets.dart';
import 'school_logo.dart';

const _pressTime = Duration(milliseconds: 110);

/// Dipakai tema tombol: label dan ikon mengecil selama ditekan.
Widget pressedContent(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) => AnimatedScale(
  scale:
      states.contains(WidgetState.pressed) &&
          !MediaQuery.disableAnimationsOf(context)
      ? .92
      : 1,
  duration: _pressTime,
  curve: Curves.easeOut,
  child: child,
);

/// Kartu dan petak menu mengecil sedikit saat disentuh.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child});
  final Widget child;
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool down) {
    if (mounted && down != _down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down && !MediaQuery.disableAnimationsOf(context) ? .96 : 1,
      duration: _pressTime,
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}

/// Pembuka aplikasi: logo membesar dan memudar masuk, lalu isi aplikasi muncul.
class LaunchReveal extends StatefulWidget {
  const LaunchReveal({super.key, required this.child});
  final Widget child;
  @override
  State<LaunchReveal> createState() => _LaunchRevealState();
}

class _LaunchRevealState extends State<LaunchReveal>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final _logoIn = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, .45, curve: Curves.easeOutCubic),
  );
  late final _appIn = CurvedAnimation(
    parent: _controller,
    curve: const Interval(.6, 1, curve: Curves.easeOutCubic),
  );

  @override
  void initState() {
    super.initState();
    final still = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (still) {
      _controller.value = 1;
    } else {
      // Di web, halaman pemuatan sudah menampilkan logo.
      _controller.forward(from: kIsWeb ? .45 : 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => Stack(
        fit: StackFit.expand,
        children: [
          Transform.scale(scale: .96 + .04 * _appIn.value, child: child),
          if (!_controller.isCompleted)
            IgnorePointer(
              child: Opacity(
                opacity: 1 - _appIn.value,
                child: ColoredBox(
                  color: Brand.blue,
                  child: Center(
                    child: Opacity(
                      opacity: _logoIn.value,
                      child: Transform.scale(
                        scale: .8 + .2 * _logoIn.value,
                        child: const LogoBadge(size: 132),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Tombol kembali tidak langsung menutup aplikasi. [onBack] mengembalikan true
/// bila sudah berpindah halaman. Di halaman awal perlu ditekan dua kali.
class ExitGuard extends StatefulWidget {
  const ExitGuard({super.key, required this.child, this.onBack});
  final Widget child;
  final bool Function()? onBack;
  @override
  State<ExitGuard> createState() => _ExitGuardState();
}

class _ExitGuardState extends State<ExitGuard> {
  static const _window = Duration(seconds: 2);
  DateTime? _asked;

  void _back() {
    if (widget.onBack?.call() ?? false) return;
    final now = DateTime.now();
    if (_asked != null && now.difference(_asked!) < _window) {
      SystemNavigator.pop();
      return;
    }
    _asked = now;
    showAppSnackbar(context, 'Tekan kembali sekali lagi untuk keluar.');
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _back();
    },
    child: widget.child,
  );
}

Duration _motion(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

/// Isi yang baru muncul memudar masuk sambil naik sedikit, satu kali saja.
/// Beri kunci baru untuk memutarnya lagi saat isinya berganti.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: _motion(context, 280),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(
        offset: Offset(0, 14 * (1 - value)),
        child: child,
      ),
    ),
  );
}

/// Angka menghitung naik saat pertama tampil. Teks selain angka, misalnya
/// jam atau tanggal, ditampilkan apa adanya.
class CountUp extends StatelessWidget {
  const CountUp(this.text, {super.key, this.style, this.textAlign});
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  static final _countable = RegExp(r'^\d+( / \d+|%| siswa)?$');
  static final _digits = RegExp(r'\d+');

  @override
  Widget build(BuildContext context) {
    if (!_countable.hasMatch(text)) {
      return Text(text, style: style, textAlign: textAlign);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: _motion(context, 700),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => Text(
        text.replaceAllMapped(
          _digits,
          (match) => '${(int.parse(match[0]!) * value).round()}',
        ),
        style: style,
        textAlign: textAlign,
      ),
    );
  }
}

/// Tanda berhasil yang membesar, untuk hasil pindai.
class SuccessMark extends StatelessWidget {
  const SuccessMark({super.key});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: _motion(context, 600),
    curve: Curves.elasticOut,
    builder: (context, value, child) =>
        Transform.scale(scale: value, child: child),
    child: const CircleAvatar(
      radius: 44,
      backgroundColor: Color(0xFF17714A),
      child: Icon(Icons.check_outlined, size: 52, color: Colors.white),
    ),
  );
}
