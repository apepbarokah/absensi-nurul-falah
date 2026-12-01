import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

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
  const Account(this.user, this.role, this.data);
  final User user;
  final AppRole role;
  final Map<String, dynamic> data;

  String get username => data['username'] as String? ?? user.email ?? '';
  String get name => data['nama'] as String? ?? user.displayName ?? username;
}

class AuthService {
  AuthService({FirebaseApp? app})
    : _auth = app == null
          ? FirebaseAuth.instance
          : FirebaseAuth.instanceFor(app: app),
      db = app == null
          ? FirebaseFirestore.instance
          : FirebaseFirestore.instanceFor(app: app);

  final FirebaseAuth _auth;
  final FirebaseFirestore db;

  Stream<User?> get authChanges => _auth.idTokenChanges();

  Future<void> signIn(String username, String password) async {
    final login = username.trim();
    await _auth.signInWithEmailAndPassword(
      email: login.contains('@') ? login : '$login@absensi.local',
      password: password,
    );
  }

  Stream<Account> watchAccount(User user) =>
      user.getIdTokenResult().asStream().asyncExpand((token) {
        final claim = token.claims?['role'];
        return db.collection('users').doc(user.uid).snapshots().map((profile) {
          final data = profile.data();
          final role = AppRole.parse(claim ?? data?['role']);
          if (data?['status'] != null && data?['status'] != 'aktif') {
            throw const AccountError(
              'Akun Anda dinonaktifkan. Hubungi admin sekolah.',
            );
          }
          if (data == null || role == null) {
            throw const AccountError(
              'Data akun belum lengkap. Hubungi admin sekolah.',
            );
          }
          return Account(user, role, data);
        });
      });

  Future<void> changePassword(
    User user,
    String oldPassword,
    String newPassword,
  ) async {
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: user.email!, password: oldPassword),
    );
    await user.updatePassword(newPassword);
  }

  Future<void> signOut() => _auth.signOut();
}

class AccountError implements Exception {
  const AccountError(this.message);
  final String message;
}

String authMessage(Object error, {required String fallback}) {
  if (error is AccountError) return error.message;
  if (error is! FirebaseAuthException) return fallback;
  return switch (error.code) {
    'user-disabled' => 'Akun Anda dinonaktifkan. Hubungi admin sekolah.',
    'invalid-email' ||
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' =>
      'Username atau kata sandi salah. Periksa lagi atau hubungi admin.',
    'network-request-failed' =>
      const bool.fromEnvironment('ABSENSI_DEMO', defaultValue: true)
          ? 'Firebase Emulator belum terjangkau. Tunggu sebentar lalu coba lagi. Jika memakai HP, periksa kabel USB.'
          : 'Periksa koneksi internet lalu coba lagi.',
    'too-many-requests' =>
      'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
    'weak-password' =>
      'Kata sandi baru terlalu lemah. Gunakan kombinasi yang lebih kuat.',
    _ => fallback,
  };
}
