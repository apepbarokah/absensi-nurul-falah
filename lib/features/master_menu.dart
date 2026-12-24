import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import 'backup.dart';
import 'promotion_screen.dart';
import 'school_api.dart';

typedef _Item = ({
  IconData icon,
  String title,
  String detail,
  VoidCallback tap,
});

/// Halaman awal Data Master: menu dikelompokkan menurut isinya.
class MasterMenu extends StatelessWidget {
  const MasterMenu({super.key, required this.api, required this.open});
  final SchoolApi api;
  final ValueChanged<String> open;

  _Item _data(String slug, IconData icon, String title, String detail) =>
      (icon: icon, title: title, detail: detail, tap: () => open(slug));

  Widget _group(BuildContext context, String title, List<_Item> items) =>
      _titled(
        context,
        title,
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (index, item) in items.indexed) ...[
                if (index > 0) const Divider(height: 1, indent: 56),
                ListTile(
                  minTileHeight: 64,
                  leading: Icon(item.icon, color: Brand.ink),
                  title: Text(
                    item.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    item.detail,
                    style: const TextStyle(fontSize: 12, color: Brand.muted),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_outlined,
                    color: Brand.muted,
                  ),
                  onTap: item.tap,
                ),
              ],
            ],
          ),
        ),
      );

  Widget _titled(BuildContext context, String title, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        child,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final people = _group(context, 'Orang', [
      _data(
        'siswa',
        Icons.people_outlined,
        'Siswa',
        'Data diri, kelas, dan status',
      ),
      _data(
        'guru',
        Icons.badge_outlined,
        'Guru',
        'Mata pelajaran dan wali kelas',
      ),
      _data(
        'akun',
        Icons.key_outlined,
        'Akun',
        'Username, kata sandi, dan akses',
      ),
    ]);
    final academic = _group(context, 'Akademik', [
      _data(
        'kelas',
        Icons.meeting_room_outlined,
        'Kelas',
        'Nama, tingkat, dan jurusan',
      ),
      _data(
        'mata-pelajaran',
        Icons.menu_book_outlined,
        'Mata Pelajaran',
        'Daftar pelajaran yang diajarkan',
      ),
      _data(
        'jadwal',
        Icons.calendar_today_outlined,
        'Jadwal',
        'Jam pelajaran setiap kelas',
      ),
    ]);
    final yearly = _group(context, 'Tahun ajaran baru', [
      (
        icon: Icons.school_outlined,
        title: 'Naik kelas',
        detail: 'Pindahkan atau luluskan siswa sekaligus',
        tap: () => Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (context) => PromotionScreen(api: api)),
        ),
      ),
    ]);
    final backup = _titled(context, 'Cadangan', BackupCard(api: api));
    return LayoutBuilder(
      builder: (context, size) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        children: size.maxWidth < 720
            ? [people, academic, yearly, backup]
            : [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Column(children: [people, backup])),
                    const SizedBox(width: 16),
                    Expanded(child: Column(children: [academic, yearly])),
                  ],
                ),
              ],
      ),
    );
  }
}
