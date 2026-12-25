import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app_theme.dart';
import 'core/widgets/app_widgets.dart';
import 'core/widgets/tiles.dart';
import 'features/school_api.dart';

String formatWib(num stamp) {
  final date = toWib(stamp);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.day} ${months[date.month - 1].substring(0, 3)} ${date.year}, ${two(date.hour)}.${two(date.minute)} WIB';
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.api, this.onChanged});
  final SchoolApi api;
  final VoidCallback? onChanged;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _updating = <String>{};
  int _page = 0;
  bool _markingAll = false;
  late Future<RowData> _future = _load();

  Future<RowData> _load() =>
      widget.api.call('notifikasiSaya', {'halaman': _page});

  void _open(int page) => setState(() {
    _page = page;
    _future = _load();
  });

  Future<void> _mark([String? id]) async {
    setState(() => id == null ? _markingAll = true : _updating.add(id));
    try {
      await widget.api.call('tandaiDibaca', {'id': ?id});
      final result = await _load();
      widget.onChanged?.call();
      if (!mounted) return;
      setState(() {
        _future = SynchronousFuture(result);
      });
      if (id == null) {
        showAppSnackbar(context, 'Semua notifikasi ditandai dibaca.');
      }
    } catch (_) {
      if (mounted) {
        showAppSnackbar(
          context,
          'Gagal menandai notifikasi. Coba lagi.',
          error: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => id == null ? _markingAll = false : _updating.remove(id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FeatureData(
      future: _future,
      onRetry: () => _open(_page),
      builder: (data) {
        final items = rows(data);
        final more = data['lanjut'] == true;
        if (items.isEmpty && _page == 0) {
          return const EmptyState(
            icon: Icons.notifications_none_outlined,
            title: 'Belum ada notifikasi.',
          );
        }
        final theme = Theme.of(context);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _markingAll || _updating.isNotEmpty
                        ? null
                        : () => _mark(),
                    child: Text(
                      _markingAll ? 'Sedang menandai…' : 'Tandai semua dibaca',
                    ),
                  ),
                ),
                GroupCard([
                  for (final item in items)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: Icon(
                        item['dibaca'] == false
                            ? Icons.notifications_active_outlined
                            : Icons.notifications_none_outlined,
                        color: item['dibaca'] == false
                            ? theme.colorScheme.primary
                            : Brand.muted,
                        semanticLabel: item['dibaca'] == false
                            ? 'Belum dibaca'
                            : null,
                      ),
                      title: Text(
                        item['judul'] as String? ?? 'Notifikasi',
                        style: TextStyle(
                          fontWeight: item['dibaca'] == false
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                      subtitle: Text(
                        [
                          if (item['isi'] case final String content) content,
                          if (item['waktu'] case final num stamp)
                            formatWib(stamp),
                        ].join('\n'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: item['dibaca'] == false
                          ? Icon(
                              Icons.circle,
                              size: 10,
                              color: theme.colorScheme.primary,
                            )
                          : null,
                      onTap:
                          item['dibaca'] != false ||
                              _markingAll ||
                              _updating.contains(item['id'])
                          ? null
                          : () => _mark(valueOf(item, 'id')),
                    ),
                ], indent: 56),
                if (_page > 0 || more)
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: _page == 0 ? null : () => _open(_page - 1),
                        child: const Text('Sebelumnya'),
                      ),
                      TextButton(
                        onPressed: more ? () => _open(_page + 1) : null,
                        child: const Text('Berikutnya'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
