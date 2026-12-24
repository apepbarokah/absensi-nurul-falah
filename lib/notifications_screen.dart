import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'core/widgets/app_widgets.dart';
import 'features/school_api.dart';

String formatWib(num stamp) {
  final date = toWib(stamp);
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.day} ${months[date.month - 1]} ${date.year}, ${two(date.hour)}.${two(date.minute)} WIB';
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
        return ListView(
          padding: const EdgeInsets.all(24),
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
            for (final item in items) ...[
              Card(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color: item['dibaca'] == false
                            ? theme.colorScheme.primary
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    title: Text(
                      item['judul'] as String? ?? 'Notifikasi',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: item['dibaca'] == false
                            ? theme.colorScheme.primary
                            : null,
                      ),
                    ),
                    subtitle: Text(
                      [
                        if (item['isi'] case final String content) content,
                        if (item['waktu'] case final num stamp)
                          formatWib(stamp),
                      ].join('\n'),
                    ),
                    leading: item['dibaca'] == false
                        ? CircleAvatar(
                            backgroundColor: theme.colorScheme.primaryContainer,
                            child: Icon(
                              Icons.notifications_active_outlined,
                              size: 19,
                              color: theme.colorScheme.primary,
                              semanticLabel: 'Belum dibaca',
                            ),
                          )
                        : const Icon(Icons.notifications_none_outlined),
                    onTap:
                        item['dibaca'] != false ||
                            _markingAll ||
                            _updating.contains(item['id'])
                        ? null
                        : () => _mark(valueOf(item, 'id')),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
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
        );
      },
    );
  }
}
