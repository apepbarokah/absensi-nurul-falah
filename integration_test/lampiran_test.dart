import 'dart:convert';

import 'package:absensi_nurul_falah/auth_service.dart';
import 'package:absensi_nurul_falah/features/school_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Server demo: akun, sesi manual, lampiran, dan rekap', (
    tester,
  ) async {
    final config = await backendConfig();
    final supabase = await Supabase.initialize(
      url: config.url,
      publishableKey: config.key,
    );
    final auth = AuthService(supabase.client);
    final api = auth.api;
    await auth.authChanges.first;
    await auth.signOut();

    Future<void> fails(Future<Object?> action, String code) => expectLater(
      action,
      throwsA(isA<SchoolError>().having((error) => error.code, 'kode', code)),
    );

    await auth.signIn('admin', 'ujiSandi123');
    final now = toWib(DateTime.now().millisecondsSinceEpoch);
    final stamp = now.millisecondsSinceEpoch.toRadixString(36);
    // Guru dan kelas baru agar tes dapat diulang tanpa jadwal bentrok.
    final subjects = rows(
      await api.call('dataMaster', {'jenis': 'mata_pelajaran'}),
    );
    Future<String> save(String type, RowData value) async => valueOf(
      await api.call('simpanMaster', {'jenis': type, 'nilai': value}),
      'id',
    );
    final digits = '${now.millisecondsSinceEpoch}'.substring(3);
    final room = await save('kelas', {
      'nama_kelas': 'Tes $stamp',
      'jurusan': 'IPA',
      'tingkat': 'XI',
    });
    final teacher = await save('guru', {
      'nip': digits,
      'nama_guru': 'Guru Tes',
      'id_mapel_1': subjects.first['id'],
    });
    final student = await save('siswa', {
      'nisn': digits,
      'nama_siswa': 'Siswa Tes',
      'jenis_kelamin': 'L',
      'id_kelas': room,
    });
    final lesson = await save('jadwal', {
      'id_kelas': room,
      'id_guru': teacher,
      'id_mapel': subjects.first['id'],
      'tanggal_jadwal': dateKey(now),
      'jam_mulai': '00:00',
      'jam_selesai': '23:59',
    });
    final account = {
      'nama': 'Guru Tes',
      'username': 'tes.$stamp',
      'role': 'guru',
      'profil': teacher,
      'password': 'ujiSandi123',
    };
    await api.call('buatAkun', account);
    await fails(api.call('buatAkun', account), 'already-exists');
    await auth.signOut();
    await fails(api.call('profilSaya'), 'unauthenticated');

    await auth.signIn('tes.$stamp', 'ujiSandi123');
    final session = await api.call('buatSesi', {
      'id_jadwal': lesson,
      'mode': 'manual',
    });
    final bytes = utf8.encode('%PDF-1.4 lampiran tes');
    final entry = {
      'id_sesi': session['id_sesi'],
      'id_siswa': student,
      'status': 'izin',
      'keterangan': 'Acara keluarga',
      'lampiran': {'name': 'izin.pdf', 'bytes': base64Encode(bytes)},
    };
    await fails(
      api.call('simpanAbsensiManual', {
        ...entry,
        'lampiran': {
          'name': 'izin.pdf',
          'bytes': base64Encode(utf8.encode('<html>')),
        },
      }),
      'invalid-argument',
    );
    await api.call('simpanAbsensiManual', entry);
    final id = '${session['id_sesi']}_$student';
    final file = await api.call('bukaLampiran', {'id': id});
    expect(file['name'], 'izin.pdf');
    expect(base64Decode(file['bytes'] as String), bytes);

    final report = rows(await api.call('rekapAbsensi')).single;
    expect(report['id'], id);
    expect(report['lampiran'], isNotNull);
    expect(report['siswa'], 'Siswa Tes');

    await api.call('simpanAbsensiManual', {
      ...entry,
      'status': 'hadir',
      'lampiran': null,
    });
    await fails(api.call('bukaLampiran', {'id': id}), 'not-found');
    await api.call('tutupSesi', {'id_sesi': session['id_sesi']});
    await fails(api.call('simpanAbsensiManual', entry), 'failed-precondition');
    await api.call('koreksiAbsensi', entry);
    expect((await api.call('bukaLampiran', {'id': id}))['name'], 'izin.pdf');
    final roster = await api.call('daftarHadir', {
      'id_sesi': session['id_sesi'],
    });
    expect(roster['bisa_dikoreksi'], isTrue);
    expect((rows(roster).single['koreksi'] as Map)['dari'], 'hadir');
    await auth.signOut();
  });
}
