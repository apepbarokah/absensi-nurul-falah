import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_service.dart';
import 'core/app_theme.dart';
import 'core/widgets/motion.dart';
import 'core/widgets/school_logo.dart';
import 'features/backup.dart';
import 'features/attendance_screen.dart';
import 'features/dashboard_screen.dart';
import 'features/gate_screen.dart';
import 'features/master_screen.dart';
import 'features/report_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';

typedef Destination = ({
  String path,
  String label,
  IconData icon,
  IconData active,
});

List<Destination> destinationsFor(AppRole role) => [
  (
    path: 'beranda',
    label: 'Beranda',
    icon: Icons.home_outlined,
    active: Icons.home_rounded,
  ),
  switch (role) {
    AppRole.admin => (
      path: 'data-master',
      label: 'Data Master',
      icon: Icons.folder_outlined,
      active: Icons.folder_rounded,
    ),
    AppRole.guru => (
      path: 'buat-qr',
      label: 'Absensi QR',
      icon: Icons.qr_code_2_outlined,
      active: Icons.qr_code_2_rounded,
    ),
    AppRole.siswa => (
      path: 'scan-qr',
      label: 'Pindai QR',
      icon: Icons.qr_code_scanner_outlined,
      active: Icons.qr_code_scanner_rounded,
    ),
    AppRole.kepalaSekolah => (
      path: 'rekap',
      label: 'Rekap',
      icon: Icons.bar_chart_outlined,
      active: Icons.bar_chart_rounded,
    ),
  },
  if (role == AppRole.admin || role == AppRole.kepalaSekolah)
    (
      path: 'gerbang',
      label: 'Gerbang',
      icon: Icons.sensor_door_outlined,
      active: Icons.sensor_door_rounded,
    ),
  if (role == AppRole.admin || role == AppRole.guru)
    (
      path: 'rekap',
      label: 'Rekap',
      icon: Icons.bar_chart_outlined,
      active: Icons.bar_chart_rounded,
    ),
  if (role == AppRole.siswa)
    (
      path: 'riwayat',
      label: 'Riwayat',
      icon: Icons.history_outlined,
      active: Icons.history_rounded,
    ),
  (
    path: 'notifikasi',
    label: 'Notifikasi',
    icon: Icons.notifications_outlined,
    active: Icons.notifications_rounded,
  ),
  (
    path: 'profil',
    label: 'Profil',
    icon: Icons.person_outline,
    active: Icons.person_rounded,
  ),
];

const masterDestinations = {
  'siswa': 'Siswa',
  'guru': 'Guru',
  'kelas': 'Kelas',
  'mata-pelajaran': 'Mata Pelajaran',
  'jadwal': 'Jadwal',
  'akun': 'Akun',
};

bool canOpenDestination(AppRole role, List<String> path) {
  if (path.length < 2 || path.first != role.code) return false;
  final section = path[1];
  if (!destinationsFor(role).any((entry) => entry.path == section)) {
    return false;
  }
  return path.length == 2 ||
      (path.length == 3 &&
          section == 'data-master' &&
          masterDestinations.containsKey(path.last));
}

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.account,
    required this.auth,
    required this.signOut,
    required this.section,
    this.detail,
    this.query,
  });
  final Account account;
  final AuthService auth;
  final Future<void> Function() signOut;
  final String section;
  final String? detail;

  /// Kata pencarian dari beranda untuk layar data.
  final String? query;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final _api = widget.auth.api;

  void _open(String path) => context.go('/${widget.account.role.code}/$path');

  /// Kembali satu tingkat: dari rincian ke menunya, dari menu ke beranda.
  bool _back() {
    if (widget.detail != null) {
      _open('data-master');
      return true;
    }
    if (widget.section != 'beranda') {
      _open('beranda');
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final destinations = destinationsFor(account.role);
    final selected = destinations.indexWhere(
      (entry) => entry.path == widget.section,
    );
    if (selected < 0) return const SizedBox.shrink();
    final title =
        masterDestinations[widget.detail] ?? destinations[selected].label;
    final tabs = destinations
        .where((entry) => entry.path != 'notifikasi')
        .toList();
    final navIndex = tabs.indexWhere((entry) => entry.path == widget.section);
    final page = switch (widget.section) {
      'beranda' => DashboardScreen(api: _api, account: account, open: _open),
      'profil' => ProfileScreen(
        account: account,
        auth: widget.auth,
        signOut: widget.signOut,
      ),
      'notifikasi' => NotificationsScreen(
        api: _api,
        onChanged: widget.auth.refreshAccount,
      ),
      'data-master' when widget.detail == null => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          for (final entry in masterDestinations.entries)
            Card(
              child: ListTile(
                title: Text(entry.value),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _open('data-master/${entry.key}'),
              ),
            ),
          BackupCard(api: _api),
        ],
      ),
      'data-master' => MasterScreen(
        key: ValueKey('${widget.detail} ${widget.query}'),
        api: _api,
        initialQuery: widget.query ?? '',
        kind: switch (widget.detail) {
          'akun' => 'users',
          'mata-pelajaran' => 'mata_pelajaran',
          final String name => name,
          _ => 'siswa',
        },
      ),
      'buat-qr' => TeacherScreen(api: _api, account: account),
      'scan-qr' => StudentScanner(api: _api, onHistory: () => _open('riwayat')),
      'gerbang' => GateScreen(api: _api, admin: account.role == AppRole.admin),
      'rekap' => ReportScreen(api: _api, account: account),
      'riwayat' => ReportScreen(api: _api, account: account, student: true),
      _ => const SizedBox.shrink(),
    };

    final desktop = kIsWeb && MediaQuery.sizeOf(context).width >= 800;
    // Setiap berpindah menu, isinya memudar masuk.
    final content = FadeSlideIn(
      key: ValueKey('${widget.section}/${widget.detail}'),
      child: page,
    );
    final home = widget.section == 'beranda';
    // Selain beranda, isi berada di lembaran membulat di bawah kepala biru.
    Widget sheet(Widget child) => home
        ? child
        : ColoredBox(
            color: Brand.blue,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              child: Material(color: Brand.page, child: child),
            ),
          );
    return ExitGuard(
      onBack: _back,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: 16,
          toolbarHeight: desktop ? 72 : 68,
          title: desktop
              ? _DashboardNavigation(
                  destinations: destinations,
                  selected: widget.section,
                  onOpen: _open,
                )
              : Row(
                  children: [
                    if (widget.detail == null) ...[
                      const LogoBadge(),
                      const SizedBox(width: 10),
                    ],
                    Flexible(
                      child: Text(
                        home ? 'SIA MA Nurul Falah' : title,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
          leading: widget.detail == null
              ? null
              : BackButton(onPressed: () => _open('data-master')),
          actions: [
            Builder(
              builder: (context) {
                final count = account.unread;
                return IconButton(
                  tooltip: count == 0
                      ? 'Notifikasi'
                      : 'Notifikasi, ${count >= 100 ? '99 lebih' : count} belum dibaca',
                  onPressed: () => _open('notifikasi'),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: .16),
                    foregroundColor: Colors.white,
                  ),
                  icon: Badge(
                    isLabelVisible: count > 0,
                    label: Text(count >= 100 ? '99+' : '$count'),
                    child: const Icon(Icons.notifications_rounded),
                  ),
                );
              },
            ),
            if (widget.section != 'profil' || desktop) ...[
              const SizedBox(width: 6),
              IconButton(
                onPressed: () => _open('profil'),
                tooltip: 'Buka profil',
                icon: Text(
                  account.role.label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Brand.blueInk,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: const StadiumBorder(),
                ),
              ),
            ],
            const SizedBox(width: 12),
          ],
        ),
        bottomNavigationBar: desktop
            ? null
            : SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                  child: Material(
                    color: Colors.white,
                    elevation: 8,
                    shadowColor: Brand.shadow,
                    borderRadius: BorderRadius.circular(32),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: NavigationBar(
                        selectedIndex: navIndex < 0 ? 0 : navIndex,
                        indicatorColor: navIndex < 0
                            ? Colors.transparent
                            : null,
                        labelBehavior:
                            NavigationDestinationLabelBehavior.alwaysShow,
                        onDestinationSelected: (index) =>
                            _open(tabs[index].path),
                        destinations: [
                          for (final entry in tabs)
                            NavigationDestination(
                              icon: Icon(entry.icon),
                              selectedIcon: Icon(entry.active),
                              label: entry.label,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
        body: desktop
            ? sheet(
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: SizedBox(
                      width: double.infinity,
                      height: double.infinity,
                      child: content,
                    ),
                  ),
                ),
              )
            : sheet(content),
      ),
    );
  }
}

class _DashboardNavigation extends StatelessWidget {
  const _DashboardNavigation({
    required this.destinations,
    required this.selected,
    required this.onOpen,
  });

  final List<Destination> destinations;
  final String selected;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const LogoBadge(),
        const SizedBox(width: 10),
        Flexible(
          flex: 1,
          child: Text(
            'SIA MA Nurul Falah',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16),
          ),
        ),
        const SizedBox(width: 28),
        Expanded(
          flex: 5,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in destinations.where(
                  (item) => item.path != 'notifikasi' && item.path != 'profil',
                ))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: TextButton.icon(
                      onPressed: () => onOpen(entry.path),
                      style: TextButton.styleFrom(
                        backgroundColor: entry.path == selected
                            ? Colors.white
                            : null,
                        foregroundColor: entry.path == selected
                            ? Brand.blueInk
                            : Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      icon: Icon(entry.icon, size: 18),
                      label: Text(entry.label),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
