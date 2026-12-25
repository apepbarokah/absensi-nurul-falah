import 'package:material_ui/material_ui.dart';

import 'auth_service.dart';
import 'core/app_theme.dart';
import 'core/widgets/app_widgets.dart';
import 'core/widgets/tiles.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.account,
    required this.auth,
    required this.signOut,
  });
  final Account account;
  final AuthService auth;
  final Future<void> Function() signOut;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _signingOut = false;

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      if (await confirmAction(
        context,
        title: 'Keluar dari akun?',
        message: 'Anda perlu masuk lagi untuk membuka aplikasi.',
        action: 'Keluar',
      )) {
        await widget.signOut();
      }
    } catch (_) {
      if (mounted) {
        showAppSnackbar(context, 'Gagal keluar. Coba lagi.', error: true);
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final student = account.role == AppRole.siswa;
    final records = {
      'Username': account.username,
      'Status akun': 'Aktif',
      if (student || account.role == AppRole.guru) ...{
        (student ? 'NISN' : 'NIP'):
            account.data[student ? 'nisn' : 'nip'] as String? ??
            'Belum tersedia',
        (student ? 'Kelas' : 'Kelas wali'):
            account.data['kelas'] as String? ??
            (student ? 'Belum tersedia' : 'Tidak ada'),
      },
    };
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    AvatarInisial(account.name, radius: 36),
                    const SizedBox(height: 12),
                    Text(
                      account.name,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      account.role.label,
                      style: const TextStyle(color: Brand.muted),
                    ),
                  ],
                ),
              ),
            ),
            GroupCard([
              for (final entry in records.entries)
                ListTile(
                  leading: Icon(switch (entry.key) {
                    'Username' => Icons.person_outlined,
                    'Status akun' => Icons.verified_user_outlined,
                    'NISN' || 'NIP' => Icons.badge_outlined,
                    _ => Icons.meeting_room_outlined,
                  }),
                  title: Text(
                    entry.key,
                    style: const TextStyle(fontSize: 12, color: Brand.muted),
                  ),
                  subtitle: Text(
                    entry.value,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
            ], indent: 56),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final changed = await showDialog<bool>(
                  context: context,
                  barrierDismissible: false,
                  builder: (context) =>
                      _PasswordDialog(change: widget.auth.changePassword),
                );
                if (changed == true && context.mounted) {
                  showAppSnackbar(context, 'Kata sandi berhasil diganti.');
                }
              },
              icon: const Icon(Icons.lock_reset_outlined),
              label: const Text('Ganti kata sandi'),
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: _signingOut ? null : _signOut,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              icon: const Icon(Icons.logout_outlined),
              label: const Text('Keluar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.change});
  final Future<void> Function(String, String) change;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _old = TextEditingController();
  final _new = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await widget.change(_old.text, _new.text);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = authMessage(
          error,
          fallback: 'Kata sandi gagal diganti. Coba lagi.',
        );
        if (_error!.startsWith('Username ')) {
          _error = 'Kata sandi lama salah. Periksa lagi.';
        }
        _busy = false;
      });
    }
  }

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Ganti kata sandi'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _old,
              obscureText: true,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Kata sandi lama'),
              validator: (value) => value == null || value.isEmpty
                  ? 'Masukkan kata sandi lama.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _new,
              obscureText: true,
              enabled: !_busy,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              decoration: const InputDecoration(
                labelText: 'Kata sandi baru',
                helperText: 'Minimal 8 karakter',
              ),
              validator: (value) => (value?.length ?? 0) < 8
                  ? 'Gunakan minimal 8 karakter.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              obscureText: true,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Konfirmasi kata sandi baru',
              ),
              validator: (value) => value != _new.text
                  ? 'Konfirmasi kata sandi belum sama.'
                  : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Menyimpan…' : 'Simpan'),
        ),
      ],
    ),
  );
}
