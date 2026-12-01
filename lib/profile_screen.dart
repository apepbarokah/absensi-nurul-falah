import 'package:material_ui/material_ui.dart';

import 'auth_service.dart';
import 'core/widgets/app_widgets.dart';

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
  Future<Map<String, String>>? _details;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    _details = _loadDetails();
  }

  Future<Map<String, String>> _loadDetails() async {
    final account = widget.account;
    if (account.role != AppRole.siswa && account.role != AppRole.guru) {
      return {};
    }
    final student = account.role == AppRole.siswa;
    final result = await widget.auth.db
        .collection(account.role.name)
        .where('uid', isEqualTo: account.user.uid)
        .limit(1)
        .get();
    final data = result.docs.firstOrNull?.data();
    final id = data?[student ? 'id_kelas' : 'wali_kelas_id_kelas'];
    String? className;
    if (id is String && id.isNotEmpty) {
      final room = await widget.auth.db.collection('kelas').doc(id).get();
      className = room.data()?['nama_kelas'] as String?;
    }
    final number = data?[student ? 'nisn' : 'nip'];
    return {
      (student ? 'NISN' : 'NIP'): number?.toString() ?? 'Belum tersedia',
      (student ? 'Kelas' : 'Kelas wali'):
          className ?? (student ? 'Belum tersedia' : 'Tidak ada'),
    };
  }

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
    final records = {'Username': account.username, 'Status akun': 'Aktif'};
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Card(
          color: const Color(0xFFF2F6FF),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            leading: AvatarInisial(account.name, radius: 22),
            title: Text(
              account.name,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            subtitle: Text(account.role.label),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Informasi akun',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final entry in records.entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.key),
                    subtitle: Text(entry.value),
                  ),
                FutureBuilder(
                  future: _details,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const LinearProgressIndicator(
                        semanticsLabel: 'Sedang memuat detail profil',
                      );
                    }
                    if (snapshot.hasError) {
                      return ErrorState(
                        message: 'Detail profil gagal dimuat.',
                        onRetry: () => setState(() {
                          _details = _loadDetails();
                        }),
                      );
                    }
                    return Column(
                      children: [
                        for (final entry in snapshot.data!.entries)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(entry.key),
                            subtitle: Text(entry.value),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.tonalIcon(
              onPressed: account.user.email == null
                  ? null
                  : () async {
                      final changed = await showDialog<bool>(
                        context: context,
                        barrierDismissible: false,
                        builder: (context) => _PasswordDialog(
                          change: (previous, next) => widget.auth
                              .changePassword(account.user, previous, next),
                        ),
                      );
                      if (changed == true && context.mounted) {
                        showAppSnackbar(
                          context,
                          'Kata sandi berhasil diganti.',
                        );
                      }
                    },
              icon: const Icon(Icons.lock_reset),
              label: const Text('Ganti kata sandi'),
            ),
            TextButton.icon(
              onPressed: _signingOut ? null : _signOut,
              icon: const Icon(Icons.logout),
              label: const Text('Keluar'),
            ),
          ],
        ),
      ],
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
