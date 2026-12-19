import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'features/school_api.dart';

enum AppRole {
  admin('Admin'),
  guru('Guru'),
  siswa('Siswa'),
  kepalaSekolah('Kepala Sekolah', 'kepala_sekolah');

  const AppRole(this.label, [this._key]);
  final String label;
  final String? _key;
  String get code => _key ?? name;

  static AppRole? parse(Object? value) {
    final code = value is String ? value.trim().toLowerCase() : null;
    return values.where((role) => role.code == code).firstOrNull;
  }
}

class Account {
  const Account(this.uid, this.role, this.data);
  final String uid;
  final AppRole role;
  final RowData data;

  String get username => data['username'] as String? ?? '';
  String get name => data['nama'] as String? ?? username;
  int get unread => (data['belum_dibaca'] as num?)?.toInt() ?? 0;
}

class AuthService {
  AuthService(this.client);
  final SupabaseClient client;
  late final api = SchoolApi(client);
  void Function()? _reload;

  /// ID akun yang sedang masuk, atau null setelah keluar.
  Stream<String?> get authChanges => client.auth.onAuthStateChange
      .map((event) => event.session?.user.id)
      .handleError((Object _) {})
      .distinct();

  Future<void> signIn(String username, String password) async {
    final login = username.trim();
    await client.auth.signInWithPassword(
      email: login.contains('@') ? login : '$login@absensi.local',
      password: password,
    );
  }

  /// Memuat profil lalu memeriksanya berkala, sehingga penonaktifan akun dan
  /// jumlah notifikasi baru terbaca tanpa koneksi realtime.
  Stream<Account> watchAccount(String uid) {
    late final StreamController<Account> controller;
    Timer? timer;
    var loaded = false;
    Future<void> load() async {
      try {
        final account = _account(uid, await api.call('profilSaya'));
        if (controller.isClosed || !controller.hasListener) return;
        loaded = true;
        controller.add(account);
      } catch (error) {
        if (controller.isClosed || !controller.hasListener) return;
        // Gangguan jaringan sesaat tidak menutup halaman yang sudah terbuka.
        if (loaded && error is! AccountError) return;
        controller.addError(error);
      }
    }

    controller = StreamController<Account>(
      onListen: () {
        _reload = load;
        unawaited(load());
        timer = Timer.periodic(const Duration(seconds: 45), (_) => load());
      },
      onCancel: () {
        timer?.cancel();
        if (_reload == load) _reload = null;
      },
    );
    return controller.stream;
  }

  void refreshAccount() => _reload?.call();

  static Account _account(String uid, RowData data) {
    if (data['status'] != 'aktif') {
      throw const AccountError(
        'Akun Anda dinonaktifkan. Hubungi admin sekolah.',
      );
    }
    final role = AppRole.parse(data['role']);
    if (role == null) {
      throw const AccountError(
        'Data akun belum lengkap. Hubungi admin sekolah.',
      );
    }
    return Account(uid, role, data);
  }

  Future<void> changePassword(String oldPassword, String newPassword) async {
    await client.auth.signInWithPassword(
      email: client.auth.currentUser!.email!,
      password: oldPassword,
    );
    await client.auth.updateUser(UserAttributes(password: newPassword));
  }

  Future<void> signOut() => client.auth.signOut(scope: SignOutScope.local);
}

class AccountError implements Exception {
  const AccountError(this.message);
  final String message;
}

String authMessage(Object error, {required String fallback}) {
  if (error is AccountError) return error.message;
  if (error is SchoolError) return apiError(error);
  if (error is AuthRetryableFetchException) {
    return 'Periksa koneksi internet lalu coba lagi.';
  }
  if (error is! AuthException) return fallback;
  return switch (error.code) {
    'user_banned' => 'Akun Anda dinonaktifkan. Hubungi admin sekolah.',
    'invalid_credentials' ||
    'validation_failed' ||
    'email_address_invalid' ||
    'user_not_found' =>
      'Username atau kata sandi salah. Periksa lagi atau hubungi admin.',
    'over_request_rate_limit' =>
      'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
    'weak_password' =>
      'Kata sandi baru terlalu lemah. Gunakan kombinasi yang lebih kuat.',
    'same_password' => 'Kata sandi baru harus berbeda dari kata sandi lama.',
    _ => fallback,
  };
}
