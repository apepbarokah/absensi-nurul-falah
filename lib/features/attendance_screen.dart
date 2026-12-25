import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../auth_service.dart';
import '../core/app_theme.dart';
import '../core/widgets/app_widgets.dart';
import '../core/widgets/motion.dart';
import '../core/widgets/segment_tabs.dart';
import '../core/widgets/tiles.dart';
import '../core/widgets/responsive_data.dart';
import 'school_api.dart';
import 'picked_file.dart';

class TeacherScreen extends StatefulWidget {
  const TeacherScreen({super.key, required this.api, required this.account});
  final SchoolApi api;
  final Account account;
  @override
  State<TeacherScreen> createState() => _TeacherScreenState();
}

class _TeacherScreenState extends State<TeacherScreen> {
  late Future<RowData> _future = _load();
  Future<RowData> _load() async {
    final data = await Future.wait([
      widget.api.call('jadwalSaya'),
      widget.api.call('sesiSaya'),
    ]);
    final now = toWib();
    final current = now.toIso8601String().substring(11, 16);
    final ongoing = rows(data.first)
        .where(
          (row) =>
              scheduleOccursOn(row, _date) &&
              valueOf(row, 'jam_mulai').compareTo(current) <= 0 &&
              valueOf(row, 'jam_selesai').compareTo(current) > 0,
        )
        .firstOrNull;
    _schedule ??= ongoing?['id'] as String?;
    return {...data.first, 'sessions': rows(data.last)};
  }

  DateTime _date = toWib();
  String? _schedule;
  int _duration = 10;
  int _late = 5;
  String? _sessionId;
  String? _token;
  bool _busy = false;
  void _refresh() => setState(() {
    _future = _load();
  });

  Future<void> _pickDate() async {
    final current = toWib();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(current.year - 1),
      lastDate: DateTime(current.year + 1, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() {
        _date = picked;
        _schedule = null;
      });
    }
  }

  Future<void> _open({String? existing, bool manual = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = existing == null
          ? await widget.api.call('buatSesi', {
              'id_jadwal': _schedule,
              'tanggal': dateKey(_date),
              'durasi': _duration,
              'batas': _late,
              'mode': manual ? 'manual' : 'qr',
            })
          : manual
          ? <String, dynamic>{}
          : await widget.api.call('tokenSesi', {'id_sesi': existing});
      if (mounted) {
        setState(() {
          _sessionId = existing ?? result['id_sesi'] as String;
          _token = result['token'] as String?;
        });
      }
    } catch (error) {
      if (mounted) showAppSnackbar(context, apiError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sessionId case final String id) {
      return SessionScreen(
        api: widget.api,
        id: id,
        role: widget.account.role,
        uid: widget.account.uid,
        token: _token,
        onDone: () => setState(() {
          _sessionId = null;
          _token = null;
          _future = _load();
        }),
      );
    }
    return FeatureData(
      future: _future,
      onRetry: _refresh,
      builder: (data) {
        final sessions = (data['sessions'] as List).cast<RowData>();
        final today = rows(data)
            .where((row) => scheduleOccursOn(row, _date))
            .toList();
        final selected = today
            .where((row) => row['id'] == _schedule)
            .firstOrNull;
        final now = toWib();
        final isToday = dateKey(_date) == dateKey(now);
        final clock = now.toIso8601String().substring(11, 16);
        String state(RowData row) {
          final id = '${row['id']}_${dateKey(_date)}';
          if (sessions.any((item) => item['id'] == id)) return 'Sudah diabsen';
          if (!isToday) return '';
          if (valueOf(row, 'jam_selesai').compareTo(clock) <= 0) {
            return 'Sudah lewat';
          }
          return valueOf(row, 'jam_mulai').compareTo(clock) <= 0
              ? 'Berlangsung'
              : 'Belum mulai';
        }

        // Jam perangkat bisa meleset sedikit, jadi diberi kelonggaran 5 menit.
        // Penentu akhirnya tetap server.
        String shifted(int minutes) => now
            .add(Duration(minutes: minutes))
            .toIso8601String()
            .substring(11, 16);
        final blocked = !isToday
            ? 'QR hanya bisa dibuat pada hari pelajaran.'
            : selected == null
            ? 'Ketuk satu pelajaran di atas dulu.'
            : state(selected) == 'Sudah diabsen'
            ? 'Pelajaran ini sudah diabsen.'
            : valueOf(selected, 'jam_mulai').compareTo(shifted(5)) > 0
            ? 'Pelajaran ini belum mulai.'
            : valueOf(selected, 'jam_selesai').compareTo(shifted(-5)) <= 0
            ? 'Jam pelajaran sudah lewat. Isi lewat Absensi terlewat di Beranda.'
            : null;
        final ready = !_busy && blocked == null;
        today.sort(
          (a, b) => valueOf(a, 'jam_mulai').compareTo(valueOf(b, 'jam_mulai')),
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final session in sessions.where(
              (item) => item['status_sesi'] == 'aktif',
            ))
              Card(
                color: Brand.blue,
                child: ListTile(
                  textColor: Colors.white,
                  iconColor: Colors.white,
                  leading: const Icon(Icons.sensors_outlined),
                  title: Text(
                    'Sesi sedang berjalan · ${session['mapel']}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(valueOf(session, 'kelas')),
                  trailing: FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _open(
                            existing: valueOf(session, 'id'),
                            manual: session['mode_absensi'] == 'manual',
                          ),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Brand.blueInk,
                    ),
                    child: const Text('Lanjutkan'),
                  ),
                ),
              ),
            Row(
              children: [
                const Expanded(child: SectionHeader('Pilih pelajaran')),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pickDate,
                  icon: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: Text(
                    isToday
                        ? 'Hari ini'
                        : dateKey(_date).split('-').reversed.join('/'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (today.isEmpty)
              const EmptyState(
                icon: Icons.event_busy_outlined,
                title: 'Tidak ada jadwal mengajar pada tanggal ini.',
              ),
            for (final row in today)
              _LessonTile(
                row: row,
                state: state(row),
                selected: row['id'] == _schedule,
                onTap: _busy
                    ? null
                    : () => setState(() => _schedule = valueOf(row, 'id')),
              ),
            if (today.isNotEmpty) ...[
              const SizedBox(height: 6),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Durasi QR', style: _label),
                      const SizedBox(height: 8),
                      SegmentTabs(
                        labels: const ['5 mnt', '10 mnt', '15 mnt', '30 mnt'],
                        selected: const [5, 10, 15, 30].indexOf(_duration),
                        onChanged: (index) => setState(
                          () => _duration = const [5, 10, 15, 30][index],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text('Batas tepat waktu', style: _label),
                      const SizedBox(height: 8),
                      SegmentTabs(
                        labels: const ['5 mnt', '10 mnt', '15 mnt'],
                        selected: const [5, 10, 15].indexOf(_late),
                        onChanged: (index) =>
                            setState(() => _late = const [5, 10, 15][index]),
                      ),
                    ],
                  ),
                ),
              ),
              PressScale(
                child: FilledButton.icon(
                  onPressed: ready ? _open : null,
                  icon: const Icon(Icons.qr_code_2_outlined),
                  label: Text(_busy ? 'Memproses…' : 'Buat QR absensi'),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: ready ? () => _open(manual: true) : null,
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Absen manual'),
              ),
              const SizedBox(height: 10),
              Text(
                blocked ?? 'QR hanya dapat dibuka selama jam pelajaran.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Brand.muted),
              ),
            ],
          ],
        );
      },
    );
  }
}

const _label = TextStyle(fontWeight: FontWeight.w700);

/// Satu pelajaran yang bisa dipilih dengan sekali ketuk.
class _LessonTile extends StatelessWidget {
  const _LessonTile({
    required this.row,
    required this.state,
    required this.selected,
    required this.onTap,
  });
  final RowData row;
  final String state;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: PressScale(
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: selected ? Brand.blue : Colors.transparent,
            width: 2,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Column(
                  children: [
                    Text(valueOf(row, 'jam_mulai'), style: _label),
                    Text(
                      valueOf(row, 'jam_selesai'),
                      style: const TextStyle(fontSize: 12, color: Brand.muted),
                    ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(valueOf(row, 'mapel'), style: _label),
                      Text(
                        [
                          valueOf(row, 'kelas'),
                          state,
                        ].where((part) => part.isNotEmpty).join(' · '),
                        style: TextStyle(
                          fontSize: 12,
                          color: state == 'Berlangsung'
                              ? Brand.blue
                              : Brand.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  selected
                      ? Icons.check_circle_outlined
                      : Icons.circle_outlined,
                  color: selected ? Brand.blue : Brand.line,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class SessionScreen extends StatefulWidget {
  const SessionScreen({
    super.key,
    required this.api,
    required this.id,
    required this.role,
    required this.uid,
    this.token,
    this.onDone,
  });
  final SchoolApi api;
  final String id;
  final AppRole role;
  final String uid;
  final String? token;
  final VoidCallback? onDone;
  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  late Future<RowData> _future = _load();
  late final _qr = ValueNotifier<String?>(
    widget.token == null ? null : _encode(widget.token!),
  );
  Timer? _rotation;
  int _end = 0;
  bool _rotating = false;
  bool _awake = false;
  bool _active = false;
  bool _polling = false;

  /// Saringan daftar: 0 semua, 1 belum tercatat, 2 sudah.
  int _who = 0;
  Timer? _ticker;
  Timer? _expiry;
  Timer? _poll;
  bool _busy = false;
  Future<RowData> _load() async {
    final result = await widget.api.call('daftarHadir', {'id_sesi': widget.id});
    _expiry?.cancel();
    final session = result['session'] as Map;
    _active = session['status_sesi'] == 'aktif';
    _end = (session['jam_ditutup'] as num).toInt();
    final showing =
        mounted &&
        widget.token != null &&
        session['status_sesi'] == 'aktif' &&
        _end > DateTime.now().millisecondsSinceEpoch;
    if (mounted) {
      if (!showing) {
        _qr.value = null;
      } else if (!(_rotation?.isActive ?? false)) {
        unawaited(_rotate());
      }
      unawaited(_wake(showing));
    }
    if (mounted && widget.onDone != null && session['status_sesi'] == 'aktif') {
      final closes = (session['jam_ditutup'] as num).toInt();
      final delay =
          math.max(0, closes - DateTime.now().millisecondsSinceEpoch) + 750;
      _expiry = Timer(Duration(milliseconds: delay), () {
        if (mounted) {
          _qr.value = null;
          unawaited(_wake(false));
          _refresh();
        }
      });
    }
    return result;
  }

  void _refresh() => setState(() {
    _future = _load();
  });
  @override
  void initState() {
    super.initState();
    if (widget.token != null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
      _poll = Timer.periodic(const Duration(seconds: 5), (_) => _update());
    }
  }

  String _encode(String token) =>
      jsonEncode({'id_sesi': widget.id, 'token': token});
  Future<void> _wake(bool enabled) async {
    if (_awake == enabled) return;
    _awake = enabled;
    try {
      await WakelockPlus.toggle(enable: enabled);
    } catch (_) {}
  }

  Future<void> _rotate() async {
    if (_rotating || _end <= DateTime.now().millisecondsSinceEpoch) return;
    _rotating = true;
    var refreshAfter = 1000;
    try {
      final result = await widget.api.call('tokenSesi', {'id_sesi': widget.id});
      refreshAfter = (result['refreshAfterMs'] as num?)?.toInt() ?? 10000;
      if (mounted && _end > DateTime.now().millisecondsSinceEpoch) {
        _qr.value = _encode(result['token'] as String);
      }
    } catch (_) {
      if (mounted) _qr.value = null;
    } finally {
      _rotating = false;
      if (mounted && _end > DateTime.now().millisecondsSinceEpoch) {
        _rotation?.cancel();
        _rotation = Timer(Duration(milliseconds: refreshAfter), () {
          unawaited(_rotate());
        });
      }
    }
  }

  Widget _liveQr(double size) => ValueListenableBuilder<String?>(
    valueListenable: _qr,
    builder: (context, value, child) => value == null
        ? Text(
            _end <= DateTime.now().millisecondsSinceEpoch
                ? 'QR telah berakhir.'
                : 'QR sedang diperbarui. Periksa koneksi jika belum muncul.',
          )
        : QrDisplay(data: value, size: size),
  );
  Future<void> _fullscreen(String title) => showDialog<void>(
    context: context,
    builder: (context) => Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: LayoutBuilder(
            builder: (context, box) =>
                _liveQr(math.min(box.maxWidth, box.maxHeight) * .85),
          ),
        ),
      ),
    ),
  );

  Future<void> _copy() async {
    final code = _qr.value;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) showAppSnackbar(context, 'Kode demo disalin.');
  }

  Future<void> _extend() async {
    setState(() => _busy = true);
    try {
      await widget.api.call('tambahWaktuSesi', {'id_sesi': widget.id});
      if (mounted) {
        _refresh();
        showAppSnackbar(context, 'Waktu QR diperpanjang sesuai batas jadwal.');
      }
    } catch (error) {
      if (mounted) showAppSnackbar(context, apiError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Memperbarui daftar hadir tanpa mengganti QR saat jaringan terganggu.
  Future<void> _update() async {
    if (_polling || _busy || !_active) return;
    _polling = true;
    try {
      final result = await _load();
      if (mounted) {
        setState(() {
          _future = SynchronousFuture(result);
        });
      }
    } catch (_) {
      // Daftar terakhir tetap tampil dan dicoba lagi 5 detik kemudian.
    } finally {
      _polling = false;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _rotation?.cancel();
    _qr.dispose();
    unawaited(_wake(false));
    _expiry?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _close(int missing) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final confirm = await confirmAction(
        context,
        title: 'Tutup sesi?',
        message:
            '$missing siswa yang belum absen akan dicatat Alpa. Perubahan setelah ini dicatat sebagai koreksi.',
        action: 'Tutup sesi',
      );
      if (!confirm || !mounted) return;
      await widget.api.call('tutupSesi', {'id_sesi': widget.id});
      if (mounted) _refresh();
    } catch (error) {
      if (mounted) showAppSnackbar(context, apiError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FeatureData(
    keepPrevious: true,
    future: _future,
    onRetry: _refresh,
    builder: (data) {
      final session = Map<String, dynamic>.from(data['session'] as Map);
      final roster = rows(data)
        ..sort(
          (a, b) => (a['status_absensi'] == null ? 0 : 1).compareTo(
            b['status_absensi'] == null ? 0 : 1,
          ),
        );
      final open = session['status_sesi'] == 'aktif';
      final owner = session['uid_guru'] == widget.uid;
      final missing = roster
          .where((row) => row['status_absensi'] == null)
          .length;
      final end = (session['jam_ditutup'] as num).toInt();
      final start = (session['jam_dibuka'] as num).toInt();
      final time = math.max(0, end - DateTime.now().millisecondsSinceEpoch);
      final remaining = Duration(milliseconds: time);
      final countdown =
          '${remaining.inMinutes}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}';
      final editable =
          open &&
          (widget.role == AppRole.admin ||
              (widget.role == AppRole.guru && owner));
      final correctable = data['bisa_dikoreksi'] == true;
      final present = roster.length - missing;
      final filtered = [
        for (final row in roster)
          if (!open ||
              _who == 0 ||
              (row['status_absensi'] == null) == (_who == 1))
            row,
      ];
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionHeader(
            open
                ? '${session['mapel']} · ${session['kelas']}'
                : 'Ringkasan sesi',
          ),
          Text('${session['kelas']} · ${session['guru']} · ${clockWib(start)}'),
          if (session['susulan'] != null)
            Text('Absensi susulan, diisi ${session['susulan']}.'),
          const SizedBox(height: 12),
          if (open && widget.token != null) ...[
            if (time > 0)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: LayoutBuilder(
                          builder: (context, size) =>
                              _liveQr(math.min(250, size.maxWidth)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        countdown,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const Text(
                        'Waktu tersisa',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Brand.muted),
                      ),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: (time / math.max(1, end - start))
                            .clamp(0, 1)
                            .toDouble(),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                        backgroundColor: Brand.page,
                        semanticsLabel: 'Sisa waktu QR',
                      ),
                      const SizedBox(height: 14),
                      ActionTiles([
                        (
                          icon: Icons.fullscreen_outlined,
                          label: 'Layar penuh',
                          onTap: () => _fullscreen(valueOf(session, 'mapel')),
                        ),
                        (
                          icon: Icons.more_time_outlined,
                          label: 'Tambah 5 menit',
                          onTap: _busy ? null : _extend,
                        ),
                        if (demoMode)
                          (
                            icon: Icons.copy_outlined,
                            label: 'Salin kode demo',
                            onTap: _copy,
                          ),
                      ]),
                    ],
                  ),
                ),
              )
            else
              const Text('QR telah berakhir.'),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _close(missing),
              icon: const Icon(Icons.stop_circle_outlined),
              label: const Text('Tutup sesi'),
            ),
          ],
          if (open && owner && session['mode_absensi'] == 'manual')
            FilledButton.icon(
              onPressed: _busy ? null : () => _close(missing),
              icon: const Icon(Icons.done_all_outlined),
              label: const Text('Selesaikan absensi manual'),
            ),
          const SizedBox(height: 16),
          SectionHeader(
            open && owner ? 'Daftar absensi kelas' : 'Daftar kehadiran',
          ),
          const SizedBox(height: 4),
          Text('$present dari ${roster.length} siswa sudah tercatat'),
          const SizedBox(height: 8),
          PersentaseBar(fraction: roster.isEmpty ? 0 : present / roster.length),
          const SizedBox(height: 12),
          CountTiles([
            for (final status in AttendanceStatus.values)
              (
                key: status.name,
                label: status.label,
                value: roster
                    .where((item) => item['status_absensi'] == status.name)
                    .length,
                color: status.color,
              ),
            if (open)
              (
                key: 'belum',
                label: 'Belum',
                value: missing,
                color: Brand.muted,
              ),
          ]),
          const SizedBox(height: 12),
          if (open && roster.isNotEmpty) ...[
            SegmentTabs(
              labels: [
                'Semua ${roster.length}',
                'Belum $missing',
                'Sudah $present',
              ],
              selected: _who,
              onChanged: (index) => setState(() => _who = index),
            ),
            const SizedBox(height: 12),
          ],
          if (correctable && roster.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                widget.role == AppRole.guru
                    ? 'Ada yang keliru? Tekan ikon pensil untuk mengoreksi, paling lama 7 hari setelah sesi.'
                    : 'Ada yang keliru? Tekan ikon pensil untuk mengoreksi.',
              ),
            ),
          if (roster.isEmpty)
            const EmptyState(
              icon: Icons.groups_outlined,
              title: 'Kelas belum memiliki siswa.',
            ),
          if (filtered.isEmpty && roster.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _who == 1
                    ? 'Semua siswa sudah tercatat.'
                    : 'Belum ada siswa yang tercatat.',
                textAlign: TextAlign.center,
              ),
            ),
          if (filtered.isNotEmpty)
            GroupCard([
              for (final row in filtered)
                ListTile(
                  leading: AvatarInisial(valueOf(row, 'siswa'), radius: 20),
                  title: Text(valueOf(row, 'siswa'), style: _label),
                  onTap: row['lampiran'] == null
                      ? null
                      : () => shareAttachment(
                          context,
                          widget.api,
                          valueOf(row, 'id'),
                        ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          row['status_absensi'] == null &&
                                  row['jam_datang'] != null
                              ? '${valueOf(row, 'nisn')} · Datang ${clockWib(row['jam_datang'])}'
                              : valueOf(row, 'keterangan').isEmpty
                              ? valueOf(row, 'nisn')
                              : valueOf(row, 'keterangan'),
                          if (row['koreksi'] case final Map fix)
                            'Dikoreksi ${fix['oleh']}, sebelumnya ${parseStatus(fix['dari'])?.label ?? '-'}',
                        ].join('\n'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      StatusBadge(status: parseStatus(row['status_absensi'])),
                    ],
                  ),
                  trailing: correctable || (editable && row['dikunci'] != true)
                      ? IconButton(
                          tooltip: correctable
                              ? 'Koreksi absensi'
                              : 'Catat absensi manual',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () async {
                            if (await _editAttendance(
                                  context,
                                  widget.api,
                                  widget.id,
                                  valueOf(row, 'id_siswa'),
                                  valueOf(row, 'siswa'),
                                  valueOf(row, 'status_absensi'),
                                  valueOf(row, 'keterangan'),
                                  correctable || widget.role == AppRole.guru,
                                  correctable,
                                ) &&
                                mounted) {
                              _refresh();
                            }
                          },
                        )
                      : null,
                ),
            ]),
          if (widget.onDone != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: widget.onDone,
                child: Text(open ? 'Kembali ke jadwal' : 'Selesai'),
              ),
            ),
        ],
      );
    },
  );
}

Future<bool> _editAttendance(
  BuildContext context,
  SchoolApi api,
  String session,
  String student,
  String name,
  String status,
  String note,
  bool manual,
  bool correction,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => _AttendanceDialog(
        api: api,
        session: session,
        student: student,
        name: name,
        status: status,
        note: note,
        manual: manual,
        correction: correction,
      ),
    ) ??
    false;

class _AttendanceDialog extends StatefulWidget {
  const _AttendanceDialog({
    required this.api,
    required this.session,
    required this.student,
    required this.name,
    required this.status,
    required this.note,
    required this.manual,
    required this.correction,
  });
  final SchoolApi api;
  final String session;
  final String student;
  final String name;
  final String status;
  final String note;
  final bool manual;
  final bool correction;
  @override
  State<_AttendanceDialog> createState() => _AttendanceDialogState();
}

class _AttendanceDialogState extends State<_AttendanceDialog> {
  late final _note = TextEditingController(
    text: widget.correction ? '' : widget.note,
  );
  late String _status = _choices.any((status) => status.name == widget.status)
      ? widget.status
      : (widget.manual ? 'hadir' : 'izin');
  List<AttendanceStatus> get _choices => widget.manual
      ? AttendanceStatus.values
      : [AttendanceStatus.izin, AttendanceStatus.sakit];
  bool get _excused => _status == 'izin' || _status == 'sakit';
  bool get _noteRequired => widget.correction || _excused;
  String? _error;
  bool _busy = false;
  ({String name, String bytes})? _attachment;
  Future<void> _pick() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
      );
      final file = files.firstOrNull;
      if (file == null || !mounted) return;
      final bytes = await readPickedFile(file, 2 * 1024 * 1024);
      if (!mounted) return;
      setState(() {
        _attachment = (name: file.name, bytes: base64Encode(bytes));
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is FormatException
              ? error.message
              : 'Berkas gagal dibuka.',
        );
      }
    }
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_noteRequired && _note.text.trim().isEmpty) {
      setState(
        () => _error = widget.correction
            ? 'Isi alasan koreksi.'
            : 'Isi keterangan.',
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.api.call(
        widget.correction
            ? 'koreksiAbsensi'
            : widget.manual
            ? 'simpanAbsensiManual'
            : 'inputIzinSakit',
        {
          'id_sesi': widget.session,
          'id_siswa': widget.student,
          'status': _status,
          'keterangan': _note.text,
          if (_excused && _attachment != null)
            'lampiran': {
              'name': _attachment!.name,
              'bytes': _attachment!.bytes,
            },
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = apiError(error);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.name),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _status,
          decoration: const InputDecoration(labelText: 'Status'),
          items: [
            for (final status in _choices)
              DropdownMenuItem(value: status.name, child: Text(status.label)),
          ],
          onChanged: _busy
              ? null
              : (value) => setState(() {
                  _status = value ?? _status;
                  _error = null;
                  if (!_excused) _attachment = null;
                }),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          enabled: !_busy,
          decoration: InputDecoration(
            labelText: widget.correction
                ? 'Alasan koreksi *'
                : _excused
                ? 'Keterangan *'
                : 'Keterangan (opsional)',
            helperText: widget.correction
                ? 'Tercatat atas nama Anda. Siswa diberi tahu jika status berubah.'
                : null,
            helperMaxLines: 3,
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
        if (_excused)
          TextButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.attach_file_outlined),
            label: Text(_attachment?.name ?? 'Pilih lampiran (opsional)'),
          ),
        if (_attachment != null)
          TextButton(
            onPressed: _busy ? null : () => setState(() => _attachment = null),
            child: const Text('Lepas lampiran'),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: Text(_busy ? 'Menyimpan…' : 'Simpan'),
      ),
    ],
  );
}

Future<void> shareAttachment(
  BuildContext context,
  SchoolApi api,
  String id,
) async {
  try {
    final result = await api.call('bukaLampiran', {'id': id});
    if (!context.mounted) return;
    final name = result['name'] as String;
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            base64Decode(result['bytes'] as String),
            name: name,
            mimeType: result['type'] as String,
          ),
        ],
        fileNameOverrides: [name],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  } catch (error) {
    if (context.mounted) showAppSnackbar(context, apiError(error), error: true);
  }
}

class StudentScanner extends StatefulWidget {
  const StudentScanner({super.key, required this.api, required this.onHistory});
  final SchoolApi api;
  final VoidCallback onHistory;
  @override
  State<StudentScanner> createState() => _StudentScannerState();
}

class _StudentScannerState extends State<StudentScanner> {
  final _camera = MobileScannerController(
    autoStart: true,
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: [BarcodeFormat.qrCode],
  );
  final _manual = TextEditingController();
  RowData? _code;
  RowData? _preview;
  RowData? _result;
  Object? _error;
  bool _busy = false;
  bool _showCamera = false;
  bool _confirmFailure = false;
  @override
  void dispose() {
    _manual.dispose();
    unawaited(_camera.dispose());
    super.dispose();
  }

  void _reset() => setState(() {
    _error = null;
    _code = null;
    _preview = null;
    _result = null;
    _confirmFailure = false;
  });
  Future<void> _scan(String raw) async {
    if (_busy || _preview != null || _result != null) return;
    try {
      final data = jsonDecode(raw);
      if (data is! Map || data['token'] is! String) {
        throw const FormatException();
      }
      final key = data['gerbang'] is String ? 'gerbang' : 'id_sesi';
      if (data[key] is! String) throw const FormatException();
      _code = {key: data[key], 'token': data['token']};
    } catch (_) {
      setState(() {
        _showCamera = false;
        _error = const FormatException();
      });
      return;
    }
    await _send();
  }

  bool get _gate => _code?['gerbang'] != null;

  Future<void> _send({bool confirm = false}) async {
    if (_busy || _code == null) return;
    setState(() {
      _busy = true;
      _showCamera = false;
      _error = null;
      _confirmFailure = confirm;
    });
    try {
      final data = await widget.api.call(
        _gate
            ? 'pindaiGerbang'
            : confirm
            ? 'konfirmasiAbsensi'
            : 'validasiQr',
        _code!,
      );
      if (mounted) {
        setState(() {
          // Absen gerbang langsung tercatat tanpa konfirmasi agar antrean cepat.
          if (confirm || _gate) {
            _result = data;
          } else {
            _preview = data;
            if (data['bukti_pindai'] case final String proof) {
              _code!['bukti_pindai'] = proof;
            }
          }
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_busy) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Memeriksa QR'),
      );
    }
    if (_error case final Object error) {
      final code = error is SchoolError ? error.code : 'invalid';
      final message = error is FormatException
          ? 'QR tidak valid. Pindai QR dari guru atau gerbang sekolah.'
          : apiError(error);
      final details = error is SchoolError ? error.details : null;
      return EmptyState(
        icon: Icons.error_outlined,
        title: message,
        detail: details is Map && details['stamp'] != null
            ? [
                ?parseStatus(details['status'])?.label,
                clockWib(details['stamp']),
              ].join(' · ')
            : null,
        action: FilledButton(
          onPressed: code == 'already-exists' && !_gate
              ? widget.onHistory
              : ([
                      'unavailable',
                      'network-request-failed',
                      'internal',
                      'unknown',
                    ].contains(code) &&
                    _code != null)
              ? () => _send(confirm: _confirmFailure)
              : _reset,
          child: Text(switch (code) {
            'already-exists' => _gate ? 'Selesai' : 'Lihat riwayat',
            'permission-denied' || 'failed-precondition' => 'Kembali',
            'unavailable' ||
            'network-request-failed' ||
            'internal' ||
            'unknown' => 'Coba lagi',
            _ => 'Scan ulang',
          }),
        ),
      );
    }
    if (_result case final RowData result) {
      return EmptyState(
        icon: Icons.check_circle_outlined,
        leading: const SuccessMark(),
        title: switch (result['gerbang']) {
          'datang' =>
            'Absen datang berhasil: ${parseStatus(result['status'])?.label ?? ''}',
          'pulang' => 'Absen pulang berhasil',
          _ =>
            'Absensi berhasil: ${parseStatus(result['status'])?.label ?? ''}',
        },
        detail:
            result['gerbang'] == 'datang' &&
                (result['menit_terlambat'] as num) > 0
            ? '${clockWib(result['waktu'])} · Terlambat ${result['menit_terlambat']} menit'
            : clockWib(result['waktu']),
        action: Wrap(
          spacing: 8,
          children: [
            TextButton(onPressed: _reset, child: const Text('Selesai')),
            if (!_gate)
              FilledButton(
                onPressed: widget.onHistory,
                child: const Text('Lihat riwayat'),
              ),
          ],
        ),
      );
    }
    if (_preview case final RowData preview) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SectionHeader('Konfirmasi kehadiran'),
          const SizedBox(height: 4),
          const Text('Pastikan pelajarannya benar.'),
          const SizedBox(height: 12),
          GroupCard([
            for (final (icon, label, value) in [
              (
                Icons.menu_book_outlined,
                'Mata pelajaran',
                valueOf(preview, 'mapel'),
              ),
              (Icons.meeting_room_outlined, 'Kelas', valueOf(preview, 'kelas')),
              (Icons.badge_outlined, 'Guru', valueOf(preview, 'guru')),
              (
                Icons.schedule_outlined,
                'Tanggal dan jam',
                '${longDate(toWib(preview['tanggal']))} · ${clockWib(preview['jam_dibuka'])}',
              ),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(
                  label,
                  style: const TextStyle(fontSize: 12, color: Brand.muted),
                ),
                subtitle: Text(value, style: _label),
              ),
            ListTile(
              title: const Text('Akan dicatat'),
              trailing: StatusBadge(
                status:
                    parseStatus(preview['status']) ?? AttendanceStatus.hadir,
              ),
            ),
          ], indent: 56),
          const SizedBox(height: 8),
          PressScale(
            child: FilledButton(
              onPressed: () => _send(confirm: true),
              child: const Text('Konfirmasi kehadiran'),
            ),
          ),
          TextButton(onPressed: _reset, child: const Text('Batal')),
        ],
      );
    }
    if (_showCamera) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => setState(() => _showCamera = false),
                  tooltip: 'Kembali',
                  icon: const Icon(Icons.arrow_back_outlined),
                ),
                const Expanded(
                  child: Text('Arahkan kamera ke QR guru atau gerbang.'),
                ),
                if (!kIsWeb)
                  IconButton(
                    onPressed: () => _camera.toggleTorch(),
                    tooltip: 'Senter',
                    icon: const Icon(Icons.flashlight_on_outlined),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                MobileScanner(
                  controller: _camera,
                  onDetect: (capture) {
                    final code = capture.barcodes.firstOrNull?.rawValue;
                    if (code != null) unawaited(_scan(code));
                  },
                  errorBuilder: (context, error) => EmptyState(
                    icon: Icons.no_photography_outlined,
                    title: 'Kamera belum dapat digunakan.',
                    detail: 'Izinkan kamera di pengaturan perangkat atau browser. Di web, buka aplikasi melalui HTTPS atau localhost.',
                    action: FilledButton(
                      onPressed: () => setState(() => _showCamera = false),
                      child: const Text('Kembali'),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: Container(
                    width: 200,
                    height: 200,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 2),
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: FadeSlideIn(
                    child: Container(
                      padding: const EdgeInsets.all(28),
                      decoration: const BoxDecoration(
                        color: Brand.page,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.qr_code_scanner_outlined,
                        size: 64,
                        color: Brand.ink,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Center(child: SectionHeader('Pindai QR absensi')),
                const SizedBox(height: 16),
                PressScale(
                  child: FilledButton.icon(
                    onPressed: () => setState(() => _showCamera = true),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Buka kamera'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const GroupCard([
          ListTile(
            leading: Icon(Icons.meeting_room_outlined),
            title: Text('Di kelas', style: _label),
            subtitle: Text('Pindai QR dari guru, lalu konfirmasi.'),
          ),
          ListTile(
            leading: Icon(Icons.sensor_door_outlined),
            title: Text('Di gerbang', style: _label),
            subtitle: Text('Pindai QR datang atau pulang. Langsung tercatat.'),
          ),
        ], indent: 56),
        if (demoMode) ...[
          const SizedBox(height: 24),
          TextField(
            controller: _manual,
            decoration: const InputDecoration(
              labelText: 'Kode demo dari guru atau gerbang',
            ),
          ),
          TextButton(
            onPressed: () => _scan(_manual.text),
            child: const Text('Periksa kode demo'),
          ),
        ],
      ],
    );
  }
}
