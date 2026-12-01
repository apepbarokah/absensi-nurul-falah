import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import 'core/widgets/app_widgets.dart';

typedef NotificationDocument = QueryDocumentSnapshot<Map<String, dynamic>>;

Query<Map<String, dynamic>> userNotifications(
  FirebaseFirestore db,
  String uid,
) => db.collection('notifikasi').where('uid_penerima', isEqualTo: uid);

String formatWib(Timestamp stamp) {
  final date = stamp.toDate().toUtc().add(const Duration(hours: 7));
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
  const NotificationsScreen({super.key, required this.db, required this.uid});
  final FirebaseFirestore db;
  final String uid;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const _pageSize = 20;
  final _cursors = <NotificationDocument>[];
  final _updating = <String>{};
  late Stream<QuerySnapshot<Map<String, dynamic>>> _stream;
  bool _markingAll = false;

  Query<Map<String, dynamic>> get _inbox =>
      userNotifications(widget.db, widget.uid);

  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    var page = _inbox.orderBy('waktu', descending: true);
    if (_cursors.isNotEmpty) page = page.startAfterDocument(_cursors.last);
    _stream = page.limit(_pageSize + 1).snapshots();
  }

  Future<void> _markRead(NotificationDocument item) async {
    setState(() => _updating.add(item.id));
    try {
      await item.reference.update({'dibaca': true});
    } catch (_) {
      if (mounted) {
        showAppSnackbar(
          context,
          'Gagal menandai notifikasi. Coba lagi.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _updating.remove(item.id));
    }
  }

  Future<void> _markAll() async {
    setState(() => _markingAll = true);
    try {
      final unread = _inbox.where('dibaca', isEqualTo: false).limit(100);
      while (true) {
        final page = await unread.get(const GetOptions(source: Source.server));
        if (page.docs.isEmpty) break;
        final batch = widget.db.batch();
        for (final item in page.docs) {
          batch.update(item.reference, {'dibaca': true});
        }
        await batch.commit();
        if (!mounted || page.docs.length < 100) break;
      }
      if (mounted) {
        showAppSnackbar(context, 'Semua notifikasi ditandai dibaca.');
      }
    } catch (_) {
      if (mounted) {
        showAppSnackbar(
          context,
          'Gagal menandai semua notifikasi. Coba lagi.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SkeletonList();
        }
        if (snapshot.hasError) {
          return ErrorState(
            message:
                'Notifikasi gagal dimuat. Periksa koneksi atau hubungi admin.',
            onRetry: () => setState(_listen),
          );
        }
        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty && _cursors.isEmpty) {
          return const EmptyState(
            icon: Icons.notifications_none,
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
                    : _markAll,
                child: Text(
                  _markingAll ? 'Sedang menandai…' : 'Tandai semua dibaca',
                ),
              ),
            ),
            for (final doc in docs.take(_pageSize)) ...[
              Card(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color: doc.data()['dibaca'] == false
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
                      doc.data()['judul'] as String? ?? 'Notifikasi',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: doc.data()['dibaca'] == false
                            ? theme.colorScheme.primary
                            : null,
                      ),
                    ),
                    subtitle: Text(
                      [
                        if (doc.data()['isi'] case final String content)
                          content,
                        if (doc.data()['waktu'] case final Timestamp stamp)
                          formatWib(stamp),
                      ].join('\n'),
                    ),
                    leading: doc.data()['dibaca'] == false
                        ? CircleAvatar(
                            backgroundColor: theme.colorScheme.primaryContainer,
                            child: Icon(
                              Icons.notifications_active_outlined,
                              size: 19,
                              color: theme.colorScheme.primary,
                              semanticLabel: 'Belum dibaca',
                            ),
                          )
                        : const Icon(Icons.notifications_none),
                    onTap:
                        doc.data()['dibaca'] != false ||
                            _markingAll ||
                            _updating.contains(doc.id)
                        ? null
                        : () => _markRead(doc),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (_cursors.isNotEmpty || docs.length > _pageSize)
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _cursors.isEmpty
                        ? null
                        : () => setState(() {
                            _cursors.removeLast();
                            _listen();
                          }),
                    child: const Text('Sebelumnya'),
                  ),
                  TextButton(
                    onPressed: docs.length <= _pageSize
                        ? null
                        : () => setState(() {
                            _cursors.add(docs[_pageSize - 1]);
                            _listen();
                          }),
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
