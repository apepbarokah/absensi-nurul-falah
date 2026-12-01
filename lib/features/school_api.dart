import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../core/widgets/app_widgets.dart';

typedef RowData = Map<String, dynamic>;

const demoProject = 'demo-absensi-u1';
String? _resolvedDemoHost;

String get demoHost {
  if (_resolvedDemoHost case final host?) return host;
  const configured = String.fromEnvironment('FIREBASE_TEST_HOST');
  if (configured.isNotEmpty) return configured;
  return !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? '10.0.2.2'
      : '127.0.0.1';
}

Future<String> resolveDemoHost() async {
  const configured = String.fromEnvironment('FIREBASE_TEST_HOST');
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  // A physical phone uses ADB reverse; an emulator uses Android's host alias.
  final candidates = android && configured.isEmpty
      ? ['127.0.0.1', '10.0.2.2']
      : [demoHost];
  for (var attempt = 0; attempt < 3; attempt++) {
    if (attempt > 0) await Future<void>.delayed(const Duration(seconds: 2));
    for (final host in candidates) {
      final client = http.Client();
      try {
        final uri = Uri(scheme: 'http', host: host, port: 9099, path: '/');
        final response = await client
            .get(uri)
            .timeout(const Duration(seconds: 2));
        if (response.statusCode == 200 &&
            jsonDecode(response.body)['authEmulator']?['ready'] == true) {
          return _resolvedDemoHost = host;
        }
      } catch (_) {
        // The background service may still be starting up or restoring USB.
      } finally {
        client.close();
      }
    }
  }
  throw const SchoolError(
    'unavailable',
    'Firebase Emulator belum terjangkau. Tunggu sebentar dan tekan Coba lagi. Jika memakai HP, periksa kabel USB.',
  );
}

class SchoolError implements Exception {
  const SchoolError(this.code, [this.message, this.details]);
  final String code;
  final String? message;
  final dynamic details;
}

class SchoolApi {
  SchoolApi(this.db);
  final FirebaseFirestore db;

  Future<RowData> call(String name, [RowData data = const {}]) async {
    if (db.app.options.projectId != demoProject) {
      try {
        final result = await FirebaseFunctions.instanceFor(app: db.app)
            .httpsCallable(name)
            .call<Map>(data);
        return Map<String, dynamic>.from(result.data);
      } on FirebaseFunctionsException catch (error) {
        throw SchoolError(error.code, error.message, error.details);
      }
    }
    // Use the callable protocol on the local emulator across Flutter targets.
    final token = await FirebaseAuth.instanceFor(app: db.app).currentUser
        ?.getIdToken();
    if (token == null) {
      throw const SchoolError('unauthenticated', 'Silakan masuk kembali.');
    }
    try {
      final response = await http
          .post(
            Uri(
              scheme: 'http',
              host: demoHost,
              port: 5001,
              path: '/$demoProject/us-central1/$name',
            ),
            headers: {
              'content-type': 'application/json',
              'authorization': 'Bearer $token',
            },
            body: jsonEncode({'data': data}),
          )
          .timeout(const Duration(seconds: 45));
      final payload = jsonDecode(utf8.decode(response.bodyBytes));
      if (payload is Map && payload['result'] is Map) {
        return Map<String, dynamic>.from(payload['result'] as Map);
      }
      if (payload is Map && payload['error'] is Map) {
        final error = payload['error'] as Map;
        throw SchoolError(
          (error['status'] as String? ?? 'unknown').toLowerCase().replaceAll(
            '_',
            '-',
          ),
          error['message'] as String?,
          error['details'],
        );
      }
      throw const SchoolError('internal');
    } on http.ClientException {
      throw const SchoolError('unavailable');
    } on TimeoutException {
      throw const SchoolError('unavailable');
    } on FormatException {
      throw const SchoolError('internal');
    }
  }
}

List<RowData> rows(RowData value) => (value['rows'] as List? ?? [])
    .map((item) => Map<String, dynamic>.from(item as Map))
    .toList();
String valueOf(RowData row, String key) => row[key]?.toString() ?? '';
String apiError(Object error) => error is SchoolError
    ? switch (error.code) {
        'unavailable' || 'network-request-failed' =>
          'Koneksi gagal. Periksa jaringan lalu coba lagi.',
        'internal' ||
        'unknown' => 'Layanan gagal merespons. Coba lagi atau hubungi admin.',
        _ => error.message ?? 'Tindakan gagal. Coba lagi.',
      }
    : 'Data gagal dimuat. Periksa koneksi lalu coba lagi.';

DateTime toWib([Object? value]) =>
    (value is num
            ? DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true)
            : DateTime.now().toUtc())
        .add(const Duration(hours: 7));
String dateKey(DateTime value) => value.toIso8601String().substring(0, 10);
String clockWib(Object? value) {
  if (value is! num) return '—';
  final date = toWib(value);
  return '${date.hour.toString().padLeft(2, '0')}.${date.minute.toString().padLeft(2, '0')} WIB';
}

bool scheduleOccursOn(RowData row, DateTime date) {
  final specificDate = valueOf(row, 'tanggal_jadwal');
  return specificDate.isEmpty
      ? int.tryParse(valueOf(row, 'hari')) == date.weekday % 7
      : specificDate == dateKey(date);
}

const weekdays = [
  'Minggu',
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
];
AttendanceStatus? parseStatus(Object? value) =>
    AttendanceStatus.values.where((entry) => entry.name == value).firstOrNull;

double presence(List<RowData> data) => data.isEmpty
    ? 0
    : data
              .where(
                (row) => ['hadir', 'terlambat'].contains(row['status_absensi']),
              )
              .length /
          data.length;
String group(double value) => value >= .9
    ? 'Baik'
    : value >= .75
    ? 'Perlu perhatian'
    : 'Rawan';
Map<String, List<RowData>> grouped(List<RowData> data, String field) {
  final result = <String, List<RowData>>{};
  for (final row in data) {
    (result[valueOf(row, field)] ??= []).add(row);
  }
  return result;
}

class FeatureData extends StatelessWidget {
  const FeatureData({
    super.key,
    required this.future,
    required this.onRetry,
    required this.builder,
    this.keepPrevious = false,
  });
  final Future<RowData> future;
  final VoidCallback onRetry;
  final Widget Function(RowData) builder;
  final bool keepPrevious;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting &&
          (!keepPrevious || !snapshot.hasData)) {
        return const SkeletonList();
      }
      if (snapshot.hasError) {
        return ErrorState(message: apiError(snapshot.error!), onRetry: onRetry);
      }
      return builder(snapshot.data ?? {});
    },
  );
}
