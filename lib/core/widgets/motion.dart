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
