import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_service.dart';
import 'core/widgets/school_logo.dart';
import 'features/attendance_screen.dart';
import 'features/dashboard_screen.dart';
import 'features/master_screen.dart';
import 'features/push_settings.dart';
import 'features/report_screen.dart';
import 'features/school_api.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';

typedef Destination = ({String path, String label, IconData icon});

List<Destination> destinationsFor(AppRole role) => [
  (path: 'beranda', label: 'Beranda', icon: Icons.home_outlined),
  switch (role) {
    AppRole.admin => (
      path: 'data-master',
      label: 'Data Master',
      icon: Icons.folder_outlined,
    ),
    AppRole.guru => (
      path: 'buat-qr',
      label: 'Absensi QR',
      icon: Icons.qr_code_2,
    ),
    AppRole.siswa => (
      path: 'scan-qr',
      label: 'Pindai QR',
      icon: Icons.qr_code_scanner,
    ),
    AppRole.kepalaSekolah => (
      path: 'rekap',
      label: 'Rekap',
      icon: Icons.bar_chart,
    ),
  },
  if (role == AppRole.admin || role == AppRole.guru)
    (path: 'rekap', label: 'Rekap', icon: Icons.bar_chart),
  if (role == AppRole.siswa)
    (path: 'riwayat', label: 'Riwayat', icon: Icons.history),
  (path: 'notifikasi', label: 'Notifikasi', icon: Icons.notifications_outlined),
  (path: 'profil', label: 'Profil', icon: Icons.person_outline),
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
  });
  final Account account;
  final AuthService auth;
  final Future<void> Function() signOut;
  final String section;
  final String? detail;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final _api = SchoolApi(widget.auth.db);
  late final _unread =
      userNotifications(widget.auth.db, widget.account.user.uid)
          .where('dibaca', isEqualTo: false)
          .limit(100)
          .snapshots()
          .map((event) => event.size);

  void _open(String path) => context.go('/${widget.account.role.code}/$path');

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
        db: widget.auth.db,
        uid: account.user.uid,
      ),
      'data-master' when widget.detail == null => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          for (final entry in masterDestinations.entries)
            Card(
              child: ListTile(
                title: Text(entry.value),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open('data-master/${entry.key}'),
              ),
            ),
        ],
      ),
      'data-master' => MasterScreen(
        key: ValueKey(widget.detail),
        api: _api,
        kind: switch (widget.detail) {
          'akun' => 'users',
          'mata-pelajaran' => 'mata_pelajaran',
          final String name => name,
          _ => 'siswa',
        },
      ),
      'buat-qr' => TeacherScreen(api: _api, account: account),
      'scan-qr' => StudentScanner(api: _api, onHistory: () => _open('riwayat')),
      'rekap' => ReportScreen(api: _api, account: account),
      'riwayat' => ReportScreen(api: _api, account: account, student: true),
      _ => const SizedBox.shrink(),
    };

    final desktop = kIsWeb && MediaQuery.sizeOf(context).width >= 800;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 20,
        toolbarHeight: desktop ? 64 : 72,
        title: desktop
            ? _DashboardNavigation(
                destinations: destinations,
                selected: widget.section,
                onOpen: _open,
              )
            : Row(
                children: [
                  const SchoolLogo(size: 32),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      widget.section == 'beranda' ? 'Absensi Siswa' : title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
        backgroundColor: desktop ? const Color(0xFFEFF4FF) : null,
        leading: widget.detail == null
            ? null
            : BackButton(onPressed: () => _open('data-master')),
        actions: [
          if (widget.section == 'notifikasi') PushSettingsButton(api: _api),
          StreamBuilder(
            stream: _unread,
            builder: (context, snapshot) {
              final count = snapshot.data ?? 0;
              return IconButton(
                tooltip: count == 0
                    ? 'Notifikasi'
                    : 'Notifikasi, ${count >= 100 ? '99 lebih' : count} belum dibaca',
                onPressed: () => _open('notifikasi'),
                icon: Badge(
                  isLabelVisible: count > 0,
                  label: Text(count >= 100 ? '99+' : '$count'),
                  child: const Icon(Icons.notifications_outlined),
                ),
              );
            },
          ),
          if (widget.section != 'profil' || desktop)
            IconButton(
              onPressed: () => _open('profil'),
              tooltip: 'Buka profil',
              icon: Text(
                account.role.label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFEFF4FF),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          const SizedBox(width: 8),
        ],
      ),
      bottomNavigationBar: desktop
          ? null
          : DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFE2EAF7))),
              ),
              child: NavigationBar(
                selectedIndex: navIndex < 0 ? 0 : navIndex,
                indicatorColor: navIndex < 0 ? Colors.transparent : null,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                onDestinationSelected: (index) => _open(tabs[index].path),
                destinations: [
                  for (final entry in tabs)
                    NavigationDestination(
                      icon: Icon(entry.icon),
                      label: entry.label,
                    ),
                ],
              ),
            ),
      body: desktop
          ? ColoredBox(
              color: const Color(0xFFF3F6FC),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1320),
                  child: SizedBox(
                    width: double.infinity,
                    height: double.infinity,
                    child: Material(
                      color: widget.section == 'beranda'
                          ? const Color(0xFFF3F6FC)
                          : Colors.white,
                      child: page,
                    ),
                  ),
                ),
              ),
            )
          : page,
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
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        const SchoolLogo(size: 36),
        const SizedBox(width: 10),
        Flexible(
          flex: 1,
          child: Text(
            'MA Nurul Falah',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              color: colors.onSurface,
              fontWeight: FontWeight.w800,
            ),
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
                            ? colors.primary
                            : null,
                        foregroundColor: entry.path == selected
                            ? colors.onPrimary
                            : colors.onSurface,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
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
