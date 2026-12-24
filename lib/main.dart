import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'app_shell.dart';
import 'auth_service.dart';
import 'core/app_theme.dart';
import 'core/widgets/app_widgets.dart';
import 'core/widgets/motion.dart';
import 'features/school_api.dart';
import 'login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LaunchReveal(child: _Bootstrap()));
}

class _Bootstrap extends StatefulWidget {
  const _Bootstrap();

  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  late Future<AuthService> _auth = _initialize();

  Future<AuthService> _initialize() async {
    final config = await backendConfig();
    final supabase = await Supabase.initialize(
      url: config.url,
      publishableKey: config.key,
    );
    return AuthService(supabase.client);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _auth,
    builder: (context, snapshot) {
      if (snapshot.data case final auth?) return MyApp(auth: auth);
      return MaterialApp(
        locale: appLocale,
        supportedLocales: const [appLocale],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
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
                    _auth = _initialize();
                  }),
                )
              : const SkeletonList(),
        ),
      );
    },
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, required this.auth});
  final AuthService auth;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final _auth = widget.auth;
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
        builder: (context, state) =>
            ExitGuard(child: LoginScreen(signIn: _auth.signIn)),
      ),
      GoRoute(
        path: '/sesi',
        builder: (context, state) => ListenableBuilder(
          listenable: _session,
          builder: (context, child) {
            final error = _session.error;
            return ExitGuard(
              child: Scaffold(
                body: error == null
                    ? const SkeletonList()
                    : EmptyState(
                        icon: Icons.error_outline_rounded,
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
            key: ValueKey(account.uid),
            account: account,
            auth: _auth,
            signOut: _session.signOut,
            section: state.pathParameters['section']!,
            query: state.uri.queryParameters['cari'],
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
    locale: appLocale,
    supportedLocales: const [appLocale],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    title: 'SIA MA Nurul Falah',
  );
}

class _Session extends ChangeNotifier {
  _Session(this._auth) {
    _authSubscription = _auth.authChanges.listen(_loadAccount);
  }

  final AuthService _auth;
  late final StreamSubscription<String?> _authSubscription;
  StreamSubscription<Account>? _profileSubscription;
  String? _user;
  bool _signingOut = false;
  int _request = 0;
  Account? account;
  Object? error;
  bool loading = true;

  void _loadAccount(String? user) {
    final request = ++_request;
    unawaited(_profileSubscription?.cancel());
    final previous = account;
    final sameAccount = user != null && previous?.uid == user;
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
    super.dispose();
  }
}
