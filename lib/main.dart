import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_shell.dart';
import 'auth_service.dart';
import 'core/app_theme.dart';
import 'core/widgets/app_widgets.dart';
import 'features/school_api.dart';
import 'features/push_settings.dart';
import 'firebase_web_options.dart';
import 'login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Bootstrap());
}

class _Bootstrap extends StatefulWidget {
  const _Bootstrap();

  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  late Future<FirebaseApp> _firebase = _initialize();

  Future<FirebaseApp> _initialize() async {
    const demo = bool.fromEnvironment('ABSENSI_DEMO', defaultValue: true);
    if (!demo) {
      return Firebase.initializeApp(
        options: kIsWeb ? webFirebaseOptions : null,
      );
    }
    final host = await resolveDemoHost();
    final app = await Firebase.initializeApp(
      name: 'absensi-demo',
      options: FirebaseOptions(
        apiKey: 'fake-key',
        appId: kIsWeb ? '1:123:web:123' : '1:123:android:123',
        messagingSenderId: '123',
        projectId: demoProject,
      ),
    );
    FirebaseFirestore.instanceFor(app: app)
        .useFirestoreEmulator(host, 8080, automaticHostMapping: false);
    await FirebaseAuth.instanceFor(app: app)
        .useAuthEmulator(host, 9099, automaticHostMapping: false);
    return app;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _firebase,
    builder: (context, snapshot) {
      if (snapshot.hasData) return MyApp(auth: AuthService(app: snapshot.data));
      return MaterialApp(
        theme: buildAppTheme(),
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: snapshot.hasError
              ? ErrorState(
                  message: switch (snapshot.error) {
                    SchoolError(:final message?) => message,
                    _ =>
                      'Aplikasi gagal dimulai. Periksa koneksi lalu coba lagi.',
                  },
                  onRetry: () => setState(() {
                    _firebase = _initialize();
                  }),
                )
              : const SkeletonList(),
        ),
      );
    },
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.auth});
  final AuthService? auth;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final _auth = widget.auth ?? AuthService();
  late final _session = _Session(_auth);
  late final _router = GoRouter(
    refreshListenable: _session,
    redirect: (context, state) {
      final path = state.uri.path;
      if (_session.loading || _session.error != null) {
        return path == '/sesi' ? null : '/sesi';
      }
      final account = _session.account;
      if (account == null) return path == '/masuk' ? null : '/masuk';
      return canOpenDestination(account.role, state.uri.pathSegments)
          ? null
          : '/${account.role.code}/beranda';
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SizedBox.shrink()),
      GoRoute(
        path: '/masuk',
        builder: (context, state) => LoginScreen(signIn: _auth.signIn),
      ),
      GoRoute(
        path: '/sesi',
        builder: (context, state) => ListenableBuilder(
          listenable: _session,
          builder: (context, child) {
            final error = _session.error;
            return Scaffold(
              body: error == null
                  ? const SkeletonList()
                  : EmptyState(
                      icon: Icons.error_outline,
                      title: authMessage(
                        error,
                        fallback: 'Data akun gagal dimuat. Periksa koneksi lalu coba lagi.',
                      ),
                      action: Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: _session.retry,
                            child: const Text('Coba lagi'),
                          ),
                          TextButton(
                            onPressed: _session.signOut,
                            child: const Text('Keluar'),
                          ),
                        ],
                      ),
                    ),
            );
          },
        ),
      ),
      GoRoute(path: '/:role/:section', builder: _buildShell),
      GoRoute(path: '/:role/:section/:detail', builder: _buildShell),
    ],
  );

  Widget _buildShell(BuildContext context, GoRouterState state) =>
      ListenableBuilder(
        listenable: _session,
        builder: (context, child) {
          final account = _session.account;
          if (account == null ||
              !canOpenDestination(account.role, state.uri.pathSegments)) {
            return const SizedBox.shrink();
          }
          return AppShell(
            key: ValueKey(account.user.uid),
            account: account,
            auth: _auth,
            signOut: _session.signOut,
            section: state.pathParameters['section']!,
            detail: state.pathParameters['detail'],
          );
        },
      );

  @override
  void dispose() {
    _router.dispose();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    routerConfig: _router,
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    title: 'Absensi MA Nurul Falah',
  );
}

class _Session extends ChangeNotifier {
  _Session(this._auth) {
    _authSubscription = _auth.authChanges.listen(_loadAccount);
    final api = SchoolApi(_auth.db);
    if (pushAvailable(api)) {
      _pushSubscription = FirebaseMessaging.instance.onTokenRefresh.listen((
        token,
      ) async {
        if (_user == null ||
            _signingOut ||
            !FirebaseMessaging.instance.isAutoInitEnabled) {
          return;
        }
        try {
          await api.call('simpanPerangkatPush', {'token': token});
        } catch (error) {
          debugPrint('Perangkat push belum dapat diperbarui.');
        }
      });
    }
  }

  final AuthService _auth;
  late final StreamSubscription<User?> _authSubscription;
  StreamSubscription<Account>? _profileSubscription;
  StreamSubscription<String>? _pushSubscription;
  User? _user;
  bool _signingOut = false;
  int _request = 0;
  Account? account;
  Object? error;
  bool loading = true;

  void _loadAccount(User? user) {
    final request = ++_request;
    unawaited(_profileSubscription?.cancel());
    final previous = account;
    final sameAccount = user != null && previous?.user.uid == user.uid;
    _user = user;
    if (!sameAccount) account = null;
    error = null;
    loading = user != null && !sameAccount;
    notifyListeners();
    if (user == null) return;
    _profileSubscription = _auth
        .watchAccount(user)
        .listen(
          (profile) {
            if (request != _request) return;
            account = profile;
            loading = false;
            notifyListeners();
          },
          onError: (Object failure) {
            if (request != _request) return;
            account = null;
            error = failure;
            loading = false;
            notifyListeners();
          },
        );
  }

  void retry() => _loadAccount(_user);

  Future<void> signOut() async {
    if (_signingOut) return;
    _signingOut = true;
    final user = _user;
    final subscription = _profileSubscription;
    _profileSubscription = null;
    _request++;
    await subscription?.cancel();
    try {
      await removePushRegistration(SchoolApi(_auth.db));
    } catch (_) {}
    try {
      await _auth.signOut();
    } catch (_) {
      if (_user == user) retry();
      rethrow;
    } finally {
      _signingOut = false;
    }
  }

  @override
  void dispose() {
    _request++;
    unawaited(_authSubscription.cancel());
    unawaited(_profileSubscription?.cancel());
    unawaited(_pushSubscription?.cancel());
    super.dispose();
  }
}
