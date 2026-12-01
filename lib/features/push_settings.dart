import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets/app_widgets.dart';
import 'school_api.dart';

bool pushAvailable(SchoolApi api) =>
    api.db.app.options.projectId != demoProject &&
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android;

Future<void> removePushRegistration(SchoolApi api) async {
  if (!pushAvailable(api)) return;
  final messaging = FirebaseMessaging.instance;
  if (!messaging.isAutoInitEnabled) return;
  try {
    final token = await messaging.getToken();
    if (token != null) {
      await api
          .call('simpanPerangkatPush', {'token': token, 'hapus': true})
          .timeout(const Duration(seconds: 4));
    }
  } finally {
    await messaging.setAutoInitEnabled(false);
    await messaging.deleteToken();
  }
}

class PushSettingsButton extends StatefulWidget {
  const PushSettingsButton({super.key, required this.api});
  final SchoolApi api;

  @override
  State<PushSettingsButton> createState() => _PushSettingsButtonState();
}

class _PushSettingsButtonState extends State<PushSettingsButton> {
  bool _busy = false;

  Future<void> _configure() async {
    if (!pushAvailable(widget.api) || _busy) return;
    final choice = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Notifikasi perangkat'),
        content: const Text(
          'Terima pemberitahuan ketika ada notifikasi baru di akun ini.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Nonaktifkan'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Aktifkan'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => _busy = true);
    try {
      if (choice) {
        final messaging = FirebaseMessaging.instance;
        final settings = await messaging.requestPermission();
        if (settings.authorizationStatus != AuthorizationStatus.authorized) {
          if (mounted) {
            showAppSnackbar(
              context,
              'Izinkan notifikasi di pengaturan perangkat.',
              error: true,
            );
          }
          return;
        }
        await messaging.setAutoInitEnabled(true);
        final token = await messaging.getToken();
        if (token == null) throw const SchoolError('unavailable');
        await widget.api.call('simpanPerangkatPush', {'token': token});
      } else {
        await removePushRegistration(widget.api);
      }
      if (mounted) {
        showAppSnackbar(
          context,
          choice
              ? 'Notifikasi perangkat aktif.'
              : 'Notifikasi perangkat dinonaktifkan.',
        );
      }
    } catch (error) {
      if (mounted) showAppSnackbar(context, apiError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => pushAvailable(widget.api)
      ? IconButton(
          onPressed: _busy ? null : _configure,
          tooltip: 'Atur notifikasi perangkat',
          icon: const Icon(Icons.notifications_active_outlined),
        )
      : const SizedBox.shrink();
}
