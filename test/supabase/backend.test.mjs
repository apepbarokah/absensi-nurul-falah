// Menguji skema SQL dan Edge Function asli di PostgreSQL tertanam.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { gzipSync } from 'node:zlib';
import { kunciPublik, kunciServer, nyalakan } from './server.mjs';
import { isiData, sandiDemo } from './seed.mjs';

const s = await nyalakan({ port: 0 });
const sql = async (teks, nilai) => (await s.db.query(teks, nilai)).rows;
async function minta(jalur, token = kunciPublik, isi, method = isi === undefined ? 'GET' : 'POST') {
  const r = await fetch(s.url + jalur, { method, headers: { apikey: kunciPublik, Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
    body: isi === undefined ? undefined : JSON.stringify(isi) });
  const teks = await r.text();
  return { ok: r.ok, status: r.status, isi: teks && JSON.parse(teks) };
}
async function login(username, password = sandiDemo, harus = true) {
  const r = await minta('/auth/v1/token?grant_type=password', undefined, { email: username + '@absensi.local', password });
  assert.equal(r.ok, harus, username + ' ' + JSON.stringify(r.isi));
  return r.isi.access_token;
}
async function panggil(nama, token, data = {}, kodeGagal) {
  const akun = ['buatAkun', 'buatAkunMassal', 'kelolaAkun'].includes(nama);
  const r = await minta(akun ? '/functions/v1/kelola-akun' : '/rest/v1/rpc/' + nama, token, akun ? { nama, data } : { data });
  if (kodeGagal) {
    assert.equal(r.ok, false, nama + ' seharusnya ditolak');
    assert.equal(r.isi.hint ?? r.isi.kode, kodeGagal, nama + ' ' + JSON.stringify(r.isi));
    return r.isi;
  }
  assert.ok(r.ok, nama + ' ' + JSON.stringify(r.isi));
  return r.isi;
}
const uji = async (nama, kerja) => { await kerja(); console.log('  ok  ' + nama); };

try {
  await isiData(s.url, kunciServer);
  const [admin, guru, guru2, siswa, siswaLain, kepsek, nonaktif] = await Promise.all(
    ['admin', 'guru', 'guru2', 'siswa', 'siswa3', 'kepsek', 'nonaktif'].map((n) => login(n)));
  const hariIni = new Date(Date.now() + 7 * 3600000).toISOString().slice(0, 10);
  // Jadwal sepanjang hari pada tanggal hari ini agar tes bisa dijalankan kapan saja.
  const slot = async (id, kelas = 'uji') => {
    await sql(`insert into jadwal(id, id_kelas, id_guru, id_mapel, hari, tanggal_jadwal, jam_mulai, jam_selesai)
      values ($1, $2, 'uji', 'matematika', extract(dow from $3::date), $3, '00:00', '23:59')`, [id, kelas, hariIni]);
    return id;
  };
  const tabel = ['users', 'kelas', 'mata_pelajaran', 'siswa', 'guru', 'jadwal', 'sesi_absensi', 'absensi', 'notifikasi', 'pengaturan_gerbang', 'absensi_harian', 'hari_libur'];

  await uji('semua tabel tertutup untuk publik dan pengguna aplikasi', async () => {
    for (const t of tabel) for (const token of [kunciPublik, siswa, guru, admin]) {
      assert.equal((await minta('/rest/v1/' + t, token)).status, 403, t);
      assert.equal((await minta('/rest/v1/' + t, token, [t === 'users' ? { uid: crypto.randomUUID() } : t === 'hari_libur' ? { tanggal: hariIni, nama: 'x' } : { id: crypto.randomUUID() }])).status, 403, t);
    }
  });
  await uji('setiap fungsi menolak publik, dan fungsi server menolak admin', async () => {
    const semua = await sql("select proname from pg_proc where pronamespace = 'public'::regnamespace");
    assert.equal(semua.length, 47);
    for (const { proname } of semua) assert.equal((await minta('/rest/v1/rpc/' + proname, kunciPublik, {})).status, 403, proname);
    for (const n of ['daftarkanAkun', 'ubahStatusAkun', 'pulihkanCadangan']) assert.equal((await minta('/rest/v1/rpc/' + n, admin, { data: {} })).status, 403);
    const bocor = await sql(`select p.proname from pg_proc p where p.pronamespace = 'private'::regnamespace
      and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')) order by 1`);
    assert.deepEqual(bocor.map((b) => b.proname), ['baca_lampiran', 'kelola_lampiran', 'lampiran_dipakai']);
  });
  await uji('akun nonaktif dan peran yang salah ditolak', async () => {
    assert.deepEqual(await panggil('profilSaya', nonaktif), { status: 'nonaktif' });
    for (const n of ['berandaData', 'jadwalSaya', 'rekapAbsensi', 'notifikasiSaya']) await panggil(n, nonaktif, {}, 'permission-denied');
    for (const n of ['dataMaster', 'simpanMaster', 'imporSiswa']) for (const t of [guru, siswa, kepsek]) await panggil(n, t, { jenis: 'siswa' }, 'permission-denied');
    for (const t of [guru, siswa, kepsek]) await panggil('buatAkun', t, {}, 'permission-denied');
    await panggil('berandaData', siswa, {}, 'permission-denied');
    await panggil('ringkasanAbsensi', guru, {}, 'permission-denied');
    assert.equal((await panggil('profilSaya', siswa)).kelas, 'XI IPA');
  });
  await uji('data master: cari, halaman, simpan, bentrok, hapus, impor', async () => {
    for (const jenis of ['siswa', 'guru', 'kelas', 'mata_pelajaran', 'jadwal', 'users']) assert.ok((await panggil('dataMaster', admin, { jenis })).rows.length, jenis);
    assert.equal((await panggil('dataMaster', admin, { jenis: 'siswa', cari: '1234567890' })).rows[0].id, 'uji');
    const h1 = await panggil('dataMaster', admin, { jenis: 'jadwal' });
    const h2 = await panggil('dataMaster', admin, { jenis: 'jadwal', cursor: h1.next });
    assert.equal(new Set([...h1.rows, ...h2.rows].map((r) => r.id)).size, 36);
    assert.equal(h2.next, null);
    const j = h1.rows[0];
    await panggil('simpanMaster', admin, { jenis: 'jadwal', nilai: { ...j, hari: String(j.hari) } }, 'already-exists');
    await panggil('simpanMaster', admin, { jenis: 'jadwal', id: j.id, nilai: { ...j, hari: String(j.hari) } });
    await panggil('simpanMaster', admin, { jenis: 'jadwal', nilai: { ...j, hari: '1', jam_mulai: '20:00', jam_selesai: '19:00' } }, 'invalid-argument');
    await panggil('hapusMaster', admin, { jenis: 'kelas', id: 'uji' }, 'failed-precondition');
    const k = await panggil('simpanMaster', admin, { jenis: 'kelas', nilai: { nama_kelas: 'Kelas uji', jurusan: 'IPA', tingkat: 'XI' } });
    await panggil('simpanMaster', admin, { jenis: 'kelas', id: k.id, nilai: { nama_kelas: 'Kelas diubah', jurusan: 'IPS', tingkat: 'XI' } });
    assert.equal((await panggil('dataMaster', admin, { jenis: 'kelas', cari: 'diubah' })).rows.length, 1);
    await panggil('hapusMaster', admin, { jenis: 'kelas', id: k.id });
    await panggil('hapusMaster', admin, { jenis: 'kelas', id: k.id }, 'not-found');
    await panggil('simpanMaster', admin, { jenis: 'kelas', id: k.id, nilai: { nama_kelas: 'a', jurusan: 'b', tingkat: 'c' } }, 'not-found');
    await panggil('simpanMaster', admin, { jenis: 'guru', id: 'uji', nilai: { nip: '9876543210', nama_guru: 'Bu Rani', id_mapel_1: 'kimia' } }, 'failed-precondition');
    const baru = { nisn: '8000000001', nama_siswa: 'Siswa Excel', id_kelas: 'xi-b', jenis_kelamin: 'P' };
    await panggil('imporSiswa', admin, { rows: [baru, { ...baru, nisn: '123' }] }, 'invalid-argument');
    assert.equal((await panggil('imporSiswa', admin, { rows: [baru] })).jumlah, 1);
    await panggil('imporSiswa', admin, { rows: [baru] }, 'already-exists');
    await panggil('simpanMaster', admin, { jenis: 'siswa', nilai: baru }, 'already-exists');
  });
  await uji('akun: buat, reset, nonaktif, aktif, dan batal bersih saat gagal', async () => {
    const a = await panggil('buatAkun', admin, { nama: 'Calon', username: 'calon.uji', role: 'kepala_sekolah', password: 'awalSandi123' });
    await login('calon.uji', 'awalSandi123');
    await panggil('buatAkun', admin, { nama: 'Calon', username: 'calon.uji', role: 'admin', password: 'awalSandi123' }, 'already-exists');
    const { password } = await panggil('kelolaAkun', admin, { id: a.uid, aksi: 'reset' });
    await login('calon.uji', 'awalSandi123', false);
    const lama = await login('calon.uji', password);
    await panggil('kelolaAkun', admin, { id: a.uid, aksi: 'nonaktif' });
    await login('calon.uji', password, false);
    await panggil('berandaData', lama, {}, 'permission-denied');
    await panggil('kelolaAkun', admin, { id: a.uid, aksi: 'aktif' });
    await login('calon.uji', password);
    await panggil('buatAkun', admin, { nama: 'X', username: 'gagal.uji', role: 'siswa', profil: 'uji', password: 'awalSandi123' }, 'failed-precondition');
    assert.equal((await sql("select 1 from auth.users where email like 'gagal.uji%'")).length, 0);
    await panggil('buatAkun', admin, { nama: 'Rana', username: 'rana.uji', role: 'siswa', profil: 'rana', password: 'awalSandi123' });
    assert.equal((await panggil('profilSaya', await login('rana.uji', 'awalSandi123'))).id_kelas, 'uji');
    const [{ uid }] = await sql("select uid from users where username = 'admin'");
    await panggil('kelolaAkun', admin, { id: uid, aksi: 'nonaktif' }, 'failed-precondition');
  });
  await uji('sesi QR: putar token, pindai, konfirmasi, lampiran, tutup', async () => {
    await panggil('buatSesi', guru2, { id_jadwal: await slot('tes-a'), durasi: 10, batas: 5 }, 'permission-denied');
    const { id_sesi, token } = await panggil('buatSesi', guru, { id_jadwal: 'tes-a', durasi: 10, batas: 5 });
    await panggil('buatSesi', guru, { id_jadwal: 'tes-a', durasi: 10, batas: 5 }, 'already-exists');
    const tutupAwal = (await panggil('daftarHadir', guru, { id_sesi })).session.jam_ditutup;
    assert.equal((await panggil('tambahWaktuSesi', guru, { id_sesi })).jam_ditutup, tutupAwal + 300000);
    await sql("update private.sesi_rahasia set diputar = now() - interval '5.01 seconds' where id_sesi = $1", [id_sesi]);
    const putar = await panggil('tokenSesi', guru, { id_sesi });
    assert.notEqual(putar.token, token);
    assert.equal(putar.refreshAfterMs, 5000);
    await panggil('tokenSesi', siswa, { id_sesi }, 'permission-denied');
    await panggil('tokenSesi', guru2, { id_sesi }, 'permission-denied');
    const qr = { id_sesi, token: putar.token };
    await panggil('validasiQr', siswa, { id_sesi, token }); // Token lama masih dalam masa toleransi.
    await panggil('validasiQr', siswaLain, qr, 'permission-denied');
    await panggil('validasiQr', siswa, { ...qr, token: 'salah' }, 'invalid-argument');
    const pindai = await panggil('validasiQr', siswa, qr);
    assert.equal(pindai.status, 'hadir');
    assert.equal(pindai.mapel, 'Matematika');
    await sql("update private.sesi_rahasia set diputar = now() - interval '7.01 seconds', token_lama_sampai = now() where id_sesi = $1", [id_sesi]);
    await panggil('validasiQr', siswa, qr, 'invalid-argument');
    const bukti = { id_sesi, bukti_pindai: pindai.bukti_pindai };
    await panggil('konfirmasiAbsensi', siswaLain, bukti, 'invalid-argument');
    assert.equal((await panggil('konfirmasiAbsensi', siswa, bukti)).status, 'hadir');
    const ulang = await panggil('konfirmasiAbsensi', siswa, bukti, 'already-exists');
    assert.equal(JSON.parse(ulang.details).status, 'hadir');

    const path = id_sesi + '/nara/' + 'a1'.repeat(16);
    const unggah = (p, t, tipe = 'application/pdf') => fetch(s.url + '/storage/v1/object/lampiran/' + p, { method: 'POST', body: '%PDF-1.4', headers: { Authorization: 'Bearer ' + t, 'Content-Type': tipe } });
    assert.equal((await unggah(path, siswa)).ok, false);
    assert.equal((await unggah(path, guru2)).ok, false);
    assert.equal((await unggah(id_sesi + '/sari/' + 'a1'.repeat(16), guru)).ok, false);
    assert.equal((await unggah(path, guru, 'text/html')).ok, false);
    const izin = { id_sesi, id_siswa: 'nara', status: 'izin', keterangan: 'Izin contoh', lampiran: { path, name: 'izin.pdf', type: 'application/pdf' } };
    await panggil('inputIzinSakit', guru, izin, 'invalid-argument');
    assert.equal((await unggah(path, guru)).ok, true);
    await panggil('inputIzinSakit', guru, { ...izin, id_siswa: 'rana' }, 'invalid-argument');
    await panggil('inputIzinSakit', guru, izin);
    await panggil('inputIzinSakit', guru2, izin, 'permission-denied');
    assert.equal((await panggil('bukaLampiran', guru, { id: id_sesi + '_nara' })).path, path);
    await panggil('bukaLampiran', siswaLain, { id: id_sesi + '_nara' }, 'permission-denied');
    const ambil = (t) => fetch(s.url + '/storage/v1/object/lampiran/' + path, { headers: { Authorization: 'Bearer ' + t } });
    assert.equal(await (await ambil(await login('siswa2'))).text(), '%PDF-1.4');
    for (const t of [siswa, siswaLain, guru2, kunciPublik]) assert.equal((await ambil(t)).ok, false);
    const hapus = (t) => minta('/storage/v1/object/lampiran', t, { prefixes: [path] }, 'DELETE');
    assert.deepEqual((await hapus(guru)).isi, []); // Berkas yang dipakai tidak bisa dihapus.
    assert.equal((await panggil('simpanAbsensiManual', guru, { id_sesi, id_siswa: 'nara', status: 'sakit', keterangan: 'Tetap', })).hapus_lampiran, null);
    assert.equal((await panggil('simpanAbsensiManual', guru, { id_sesi, id_siswa: 'nara', status: 'hadir' })).hapus_lampiran, path);
    assert.equal((await hapus(guru)).isi.length, 1);

    await panggil('tutupSesi', guru2, { id_sesi }, 'permission-denied');
    assert.equal((await panggil('tutupSesi', guru, { id_sesi })).alpa, 3);
    const akhir = await panggil('daftarHadir', guru, { id_sesi });
    assert.equal(akhir.session.status_sesi, 'ditutup');
    assert.ok(akhir.rows.every((r) => r.dikunci && r.status_absensi));
    await panggil('inputIzinSakit', guru, { id_sesi, id_siswa: 'nara', status: 'sakit', keterangan: 'Uji' }, 'failed-precondition');
    await panggil('validasiQr', siswa, { id_sesi, token: 'apa-saja' }, 'invalid-argument');
    assert.equal((await sql('select 1 from private.sesi_rahasia where id_sesi = $1', [id_sesi])).length, 0);
  });
  await uji('terlambat, kedaluwarsa, tutup otomatis, dan kiriman ganda', async () => {
    const t = await panggil('buatSesi', guru, { id_jadwal: await slot('tes-b'), durasi: 10, batas: 5 });
    await sql("update sesi_absensi set batas_tepat_waktu = now() - interval '1 minute' where id = $1", [t.id_sesi]);
    assert.equal((await panggil('validasiQr', siswa, t)).status, 'terlambat');
    const dua = await Promise.all([1, 2].map(() => minta('/rest/v1/rpc/konfirmasiAbsensi', siswa, { data: t })));
    assert.equal(dua.filter((r) => r.ok).length, 1);
    assert.equal(dua.find((r) => !r.ok).isi.hint, 'already-exists');
    await sql("update sesi_absensi set jam_ditutup = now() - interval '1 second' where id = $1", [t.id_sesi]);
    await panggil('validasiQr', siswa, t, 'deadline-exceeded');
    await sql('select private.tutup_kedaluwarsa()');
    assert.equal((await sql('select status_sesi from sesi_absensi where id = $1', [t.id_sesi]))[0].status_sesi, 'ditutup');
    const u = await panggil('buatSesi', guru, { id_jadwal: await slot('tes-c'), durasi: 5, batas: 5 });
    await sql("update sesi_absensi set jam_ditutup = now() - interval '1 second' where id = $1", [u.id_sesi]);
    const daftar = await panggil('daftarHadir', guru, { id_sesi: u.id_sesi });
    assert.ok(daftar.rows.every((r) => r.status_absensi === 'alpa' && r.dikunci));
    await sql(`insert into jadwal(id, id_kelas, id_guru, id_mapel, hari, tanggal_jadwal, jam_mulai, jam_selesai)
      values ('besok', 'uji', 'uji', 'matematika', extract(dow from $1::date + 1), $1::date + 1, '00:00', '23:59')`, [hariIni]);
    await panggil('buatSesi', guru, { id_jadwal: 'besok', durasi: 5, batas: 5 }, 'failed-precondition');
  });
  await uji('absensi manual', async () => {
    const m = await panggil('buatSesi', guru, { id_jadwal: await slot('tes-d'), mode: 'manual' });
    assert.equal(m.token, null);
    const d = { id_sesi: m.id_sesi };
    await panggil('tokenSesi', guru, d, 'failed-precondition');
    assert.ok(!(await panggil('sesiSaya', siswa)).rows.some((r) => r.id === m.id_sesi));
    assert.ok((await panggil('sesiSaya', guru)).rows.some((r) => r.id === m.id_sesi));
    await panggil('simpanAbsensiManual', siswa, { ...d, id_siswa: 'uji', status: 'hadir' }, 'permission-denied');
    await panggil('simpanAbsensiManual', guru, { ...d, id_siswa: 'sari', status: 'alpa' }, 'not-found');
    await panggil('simpanAbsensiManual', guru, { ...d, id_siswa: 'uji', status: 'izin' }, 'invalid-argument');
    await panggil('inputIzinSakit', admin, { ...d, id_siswa: 'uji', status: 'hadir' }, 'invalid-argument');
    await panggil('simpanAbsensiManual', guru, { ...d, id_siswa: 'uji', status: 'hadir' });
    await panggil('inputIzinSakit', admin, { ...d, id_siswa: 'nara', status: 'sakit', keterangan: 'Sakit' });
    assert.equal((await panggil('tutupSesi', guru, d)).alpa, 3);
  });
  await uji('koreksi setelah sesi ditutup: cakupan, batas waktu, riwayat, dan lampiran', async () => {
    const mundur = (n) => new Date(Date.parse(hariIni) - n * 86400000).toISOString().slice(0, 10);
    const sesi = 'contoh-a-' + mundur(1);
    const k = { id_sesi: sesi, id_siswa: 'uji', status: 'sakit', keterangan: 'Surat dokter menyusul' };
    const isi = async (id_siswa = 'uji', id_sesi = sesi, t = admin) => (await panggil('daftarHadir', t, { id_sesi })).rows.find((r) => r.id_siswa === id_siswa);
    await sql("update absensi set status_absensi = 'alpa', keterangan = '' where id = $1", [sesi + '_uji']);
    const jam = (await isi()).jam_absen;
    for (const t of [siswa, kepsek, guru2]) await panggil('koreksiAbsensi', t, k, 'permission-denied');
    await panggil('koreksiAbsensi', guru, { ...k, status: 'hadir', keterangan: ' ' }, 'invalid-argument'); // Alasan selalu wajib.
    await panggil('koreksiAbsensi', guru, { ...k, status: 'lain' }, 'invalid-argument');
    await panggil('koreksiAbsensi', guru, { ...k, id_siswa: 'sari' }, 'not-found');
    await panggil('koreksiAbsensi', guru, k);
    let baris = await isi();
    assert.deepEqual([baris.status_absensi, baris.keterangan, baris.dikunci, baris.jam_absen], ['sakit', k.keterangan, true, jam]);
    assert.deepEqual([baris.koreksi.oleh, baris.koreksi.dari], ['Bu Rani', 'alpa']);
    assert.ok((await panggil('notifikasiSaya', siswa)).rows.some((n) => n.judul === 'Absensi dikoreksi' && n.isi.includes('Alpa menjadi Sakit')));
    // Guru dibatasi 7 hari, admin tidak.
    assert.equal((await panggil('daftarHadir', guru, { id_sesi: 'contoh-a-' + mundur(7) })).bisa_dikoreksi, true);
    const lama = { ...k, id_sesi: 'contoh-a-' + mundur(8) };
    assert.equal((await panggil('daftarHadir', guru, { id_sesi: lama.id_sesi })).bisa_dikoreksi, false);
    await panggil('koreksiAbsensi', guru, lama, 'failed-precondition');
    await panggil('koreksiAbsensi', admin, lama);
    assert.equal((await panggil('daftarHadir', admin, { id_sesi: lama.id_sesi })).bisa_dikoreksi, true);
    assert.equal((await panggil('daftarHadir', kepsek, { id_sesi: sesi })).bisa_dikoreksi, false);
    // Lampiran bisa menyusul, dengan batas yang sama.
    const unggah = async (p, t) => (await fetch(s.url + '/storage/v1/object/lampiran/' + p, { method: 'POST', body: '%PDF-1.4', headers: { Authorization: 'Bearer ' + t, 'Content-Type': 'application/pdf' } })).ok;
    const path = sesi + '/uji/' + 'b2'.repeat(16);
    for (const [p, t] of [[path, guru2], [path, siswa], [lama.id_sesi + '/uji/' + 'b2'.repeat(16), guru], [sesi + '/sari/' + 'b2'.repeat(16), guru]]) assert.equal(await unggah(p, t), false);
    assert.equal(await unggah(path, guru), true);
    await panggil('koreksiAbsensi', guru, { ...k, lampiran: { path, name: 'surat.pdf', type: 'application/pdf' } });
    assert.equal((await panggil('bukaLampiran', guru, { id: sesi + '_uji' })).path, path);
    assert.equal((await panggil('koreksiAbsensi', admin, { ...k, status: 'hadir', keterangan: 'Salah orang' })).hapus_lampiran, path);
    assert.deepEqual((await sql('select dari, ke from private.koreksi_absensi where id_absensi = $1 order by id', [sesi + '_uji'])).map((r) => r.dari + '>' + r.ke),
      ['alpa>sakit', 'sakit>sakit', 'sakit>hadir']);
    // Siswa yang pindah kelas tetap ada di sesi lama dan bisa dikoreksi.
    await sql("update siswa set id_kelas = 'xi-b' where id = 'nara'");
    assert.ok(await isi('nara'));
    await panggil('koreksiAbsensi', admin, { ...k, id_siswa: 'nara' });
    await sql("update siswa set id_kelas = 'uji' where id = 'nara'");
    // Sesi berjalan memakai input biasa. Sesi yang waktunya habis ditutup dulu.
    const jalan = await panggil('buatSesi', guru, { id_jadwal: await slot('tes-k'), durasi: 5, batas: 5 });
    await panggil('koreksiAbsensi', guru, { ...k, id_sesi: jalan.id_sesi }, 'failed-precondition');
    await sql("update sesi_absensi set jam_ditutup = now() - interval '1 second' where id = $1", [jalan.id_sesi]);
    await panggil('koreksiAbsensi', guru, { ...k, id_sesi: jalan.id_sesi });
    assert.equal((await isi('uji', jalan.id_sesi)).koreksi.dari, 'alpa');
    assert.equal((await isi('nara', jalan.id_sesi)).status_absensi, 'alpa');
  });
  await uji('rekap hanya sesuai cakupan dan filter', async () => {
    const r1 = await panggil('rekapAbsensi', siswa);
    assert.ok(r1.catatan.length && r1.catatan.every((c) => c[1] === 'uji'));
    const r2 = await panggil('rekapAbsensi', guru);
    assert.ok(Object.values(r2.sesi).length && Object.values(r2.sesi).every((x) => x.id_kelas === 'uji'));
    assert.ok(Object.values((await panggil('rekapAbsensi', guru2)).sesi).every((x) => x.id_kelas !== 'uji'));
    assert.equal(new Set(Object.values((await panggil('rekapAbsensi', kepsek)).sesi).map((x) => x.id_kelas)).size, 6);
    assert.ok((await panggil('rekapAbsensi', admin, { status: ['izin'], kelas: 'uji' })).catatan.every((c) => c[2] === 'izin'));
    assert.equal(Object.keys((await panggil('rekapAbsensi', guru, { sesi_terakhir: true })).sesi).length, 1);
    await panggil('rekapAbsensi', admin, { dari: '2026-02-30' }, 'invalid-argument');
    // Ringkasan per siswa harus sama dengan rincian, dengan cakupan yang sama.
    for (const t of [admin, guru, guru2, kepsek, siswa]) {
      const rinci = await panggil('rekapAbsensi', t);
      const hitung = {};
      for (const [sesi, w, st] of rinci.catatan) { const k = [rinci.sesi[sesi].id_kelas, w, st].join(); hitung[k] = (hitung[k] ?? 0) + 1; }
      const { ringkas } = await panggil('rekapAbsensi', t, { ringkas: true });
      assert.deepEqual(Object.fromEntries(ringkas.map((r) => [[r.id_kelas, r.id_siswa, r.status_absensi].join(), r.n])), hitung);
    }
    // Rapor satu siswa tetap dibatasi cakupan guru.
    assert.ok((await panggil('rekapAbsensi', kepsek, { siswa: 'nara' })).catatan.every((c) => c[1] === 'nara'));
    assert.equal((await panggil('rekapAbsensi', guru, { siswa: 'sari' })).catatan.length, 0);
    assert.ok((await panggil('rekapAbsensi', siswa, { siswa: 'nara' })).catatan.every((c) => c[1] === 'uji'));
    const tanda = await panggil('filterRekap', guru);
    assert.equal(tanda.kepala_sekolah, 'Calon'); // Akun kepala sekolah terbaru, dibuat pada tes akun.
    assert.equal(tanda.kelas.find((k) => k.id === 'uji').wali, 'Bu Rani');
    await panggil('daftarHadir', guru2, { id_sesi: 'contoh-a-' + hariIni }, 'permission-denied');
    assert.equal((await panggil('filterRekap', admin)).kelas.length, 6);
    assert.ok((await panggil('filterRekap', siswa)).kelas.every((k) => k.id === 'uji'));
  });
  await uji('notifikasi hanya milik sendiri', async () => {
    const a = await panggil('notifikasiSaya', admin);
    assert.ok(!a.rows.some((n) => n.judul === 'Notifikasi privat guru'));
    await panggil('tandaiDibaca', siswa, { id: a.rows[0].id });
    const jumlah = (await panggil('profilSaya', admin)).belum_dibaca;
    await panggil('tandaiDibaca', admin, { id: a.rows[0].id });
    assert.equal((await panggil('profilSaya', admin)).belum_dibaca, jumlah - 1);
    await panggil('tandaiDibaca', admin);
    assert.equal((await panggil('profilSaya', admin)).belum_dibaca, 0);
  });
  await uji('gerbang: datang, pulang, manual, alpa, dan pengaturan', async () => {
    const jadwal = { datang_mulai: '06:00', datang_batas: '07:00', datang_tutup: '09:00', pulang_mulai: '14:00', pulang_tutup: '15:00', hari_aktif: [1, 2, 3, 4, 5, 6] };
    assert.deepEqual((await panggil('gerbangSaya', siswa)).pengaturan, jadwal);
    for (const t of [guru, siswa, kepsek]) {
      for (const n of ['tokenGerbang', 'simpanGerbang', 'tandaiAlpaGerbang', 'simpanPengaturanGerbang']) await panggil(n, t, { jenis: 'datang', tanggal: hariIni }, 'permission-denied');
    }
    for (const t of [guru2, siswa]) await panggil('rekapGerbang', t, {}, 'permission-denied');
    // Wali kelas hanya melihat kelasnya, walau meminta kelas lain.
    for (const isi of [{}, { kelas: 'xi-b' }]) {
      const r = (await panggil('rekapGerbang', guru, isi)).rows;
      assert.ok(r.length > 0 && r.every((x) => x.id_kelas === 'uji'));
    }
    for (const t of [guru, admin]) await panggil('pindaiGerbang', t, { gerbang: 'datang', token: 'x' }, 'permission-denied');
    // Urutan jam, format, dan hari diperiksa.
    for (const salah of [{ datang_batas: '05:00' }, { pulang_mulai: '08:00' }, { pulang_tutup: '7:00' }, { datang_mulai: null }, { hari_aktif: [] }, { hari_aktif: [7] }]) {
      await panggil('simpanPengaturanGerbang', admin, { ...jadwal, ...salah }, 'invalid-argument');
    }
    await panggil('simpanPengaturanGerbang', admin, { ...jadwal, hari_aktif: [5, 1, 1] });
    assert.deepEqual((await panggil('rekapGerbang', kepsek)).pengaturan.hari_aktif, [1, 5]);
    const atur = (isi) => sql('update pengaturan_gerbang set ' + isi);
    // Tutup: di luar jam dan di hari libur.
    await atur("hari_aktif = '{0,1,2,3,4,5,6}', datang_mulai = '00:00', datang_batas = '00:00', datang_tutup = '00:00', pulang_mulai = '00:00', pulang_tutup = '00:00'");
    for (const jenis of ['datang', 'pulang']) await panggil('tokenGerbang', admin, { jenis }, 'failed-precondition');
    await panggil('tokenGerbang', admin, { jenis: 'lain' }, 'invalid-argument');
    await atur("datang_batas = '23:59', datang_tutup = '24:00', pulang_tutup = '24:00', hari_aktif = '{}'");
    await panggil('tokenGerbang', admin, { jenis: 'datang' }, 'failed-precondition');
    await atur("hari_aktif = '{0,1,2,3,4,5,6}'");
    // Token berganti tiap 5 detik, dan QR datang tidak berlaku untuk pulang.
    const a = await panggil('tokenGerbang', admin, { jenis: 'datang' });
    assert.equal(a.refreshAfterMs, 5000);
    assert.equal((await panggil('tokenGerbang', admin, { jenis: 'datang' })).token, a.token);
    const pulang = await panggil('tokenGerbang', admin, { jenis: 'pulang' });
    await panggil('pindaiGerbang', siswa, { gerbang: 'pulang', token: a.token }, 'invalid-argument');
    await panggil('pindaiGerbang', siswa, { gerbang: 'pulang', token: pulang.token }, 'failed-precondition');
    await sql("update private.gerbang_rahasia set diputar = now() - interval '5.01 seconds' where jenis = 'datang'");
    const b = await panggil('tokenGerbang', admin, { jenis: 'datang' });
    assert.notEqual(b.token, a.token);
    // Token lama masih dalam toleransi, dan kiriman ganda hanya tercatat sekali.
    const dua = await Promise.all([1, 2].map(() => minta('/rest/v1/rpc/pindaiGerbang', siswa, { data: { gerbang: 'datang', token: a.token } })));
    assert.equal(dua.filter((r) => r.ok).length, 1);
    const hasil = dua.find((r) => r.ok).isi;
    assert.deepEqual([hasil.gerbang, hasil.status, hasil.menit_terlambat], ['datang', 'hadir', 0]);
    assert.equal(JSON.parse(dua.find((r) => !r.ok).isi.details).status, 'hadir');
    await sql("update private.gerbang_rahasia set diputar = now() - interval '7.01 seconds', token_lama_sampai = now() where jenis = 'datang'");
    for (const token of [a.token, b.token]) await panggil('pindaiGerbang', siswaLain, { gerbang: 'datang', token }, 'invalid-argument');
    const p2 = await panggil('tokenGerbang', admin, { jenis: 'pulang' });
    assert.equal((await panggil('pindaiGerbang', siswa, { gerbang: 'pulang', token: p2.token })).gerbang, 'pulang');
    await panggil('pindaiGerbang', siswa, { gerbang: 'pulang', token: p2.token }, 'already-exists');
    const saya = (await panggil('gerbangSaya', siswa)).hari_ini;
    assert.ok(saya.jam_pulang >= saya.jam_datang);
    // Terlambat dihitung dari batas datang.
    await atur("datang_batas = to_char((now() at time zone 'Asia/Jakarta') - interval '3 minutes', 'HH24:MI')");
    const c = await panggil('tokenGerbang', admin, { jenis: 'datang' });
    const telat = await panggil('pindaiGerbang', siswaLain, { gerbang: 'datang', token: c.token });
    assert.equal(telat.status, 'terlambat');
    assert.ok([2, 3].includes(telat.menit_terlambat));
    // Catatan manual.
    const lalu = '2026-12-01'; const m = { id_siswa: 'nara', tanggal: lalu };
    await atur("datang_batas = '07:00', pulang_mulai = '14:00'");
    await panggil('simpanGerbang', admin, { ...m, status: 'datang' }, 'invalid-argument');
    await panggil('simpanGerbang', admin, { ...m, status: 'datang', jam_datang: '07:10', jam_pulang: '06:00', keterangan: 'x' }, 'invalid-argument');
    await panggil('simpanGerbang', admin, { ...m, status: 'datang', jam_datang: '07:10', jam_pulang: '11:00' }, 'invalid-argument');
    await panggil('simpanGerbang', admin, { ...m, status: 'izin' }, 'invalid-argument');
    await panggil('simpanGerbang', admin, { ...m, tanggal: '2999-01-01', status: 'alpa' }, 'invalid-argument');
    await panggil('simpanGerbang', admin, { ...m, id_siswa: 'tidak-ada', status: 'alpa' }, 'not-found');
    await panggil('simpanGerbang', admin, { ...m, status: 'datang', jam_datang: '07:10', jam_pulang: '11:00', keterangan: 'Periksa gigi' });
    let baris = (await panggil('rekapGerbang', kepsek, { dari: lalu })).rows;
    assert.equal(baris.length, (await sql('select count(*)::int as n from siswa'))[0].n);
    assert.deepEqual([baris.find((r) => r.id_siswa === 'nara')].map((r) => [r.status_absensi, r.menit_terlambat, r.keterangan]), [['terlambat', 10, 'Periksa gigi']]);
    assert.equal((await panggil('rekapGerbang', admin, { dari: lalu, sampai: '2026-12-03' })).rows.length, 1);
    assert.ok((await panggil('rekapGerbang', admin, { dari: lalu, kelas: 'xi-b' })).rows.every((r) => r.id_kelas === 'xi-b'));
    await panggil('rekapGerbang', admin, { dari: '2026-01-01', sampai: '2026-12-01' }, 'invalid-argument');
    // Ringkasan per siswa menerima rentang panjang, dan siswa aktif tanpa catatan tetap tampil dengan nol.
    const panjang = { dari: '2026-01-01', sampai: lalu, ringkas: true };
    const padat = (await panggil('rekapGerbang', admin, panjang)).rows;
    assert.equal(padat.length, baris.length);
    const catat = (await sql("select status_absensi as s, menit_terlambat as m, jam_datang is not null and jam_pulang is null as t from absensi_harian where id_siswa = 'nara' and tanggal between '2026-01-01' and $1", [lalu]));
    const nara = padat.find((r) => r.id_siswa === 'nara');
    for (const s of ['hadir', 'terlambat', 'izin', 'sakit', 'alpa']) assert.equal(nara[s], catat.filter((r) => r.s === s).length);
    assert.ok(nara.terlambat >= 1);
    assert.deepEqual([nara.menit_terlambat, nara.tanpa_pulang], [catat.reduce((n, r) => n + r.m, 0), catat.filter((r) => r.t).length]);
    assert.ok(padat.some((r) => r.hadir + r.terlambat + r.izin + r.sakit + r.alpa === 0));
    await panggil('rekapGerbang', admin, { ...panjang, dari: '2024-01-01' }, 'invalid-argument');
    await panggil('rekapGerbang', guru2, panjang, 'permission-denied');
    const wali = (await panggil('rekapGerbang', guru, { ...panjang, kelas: 'xi-b' })).rows;
    assert.ok(wali.length > 0 && wali.every((r) => r.id_kelas === 'uji'));
    assert.equal((await panggil('tandaiAlpaGerbang', admin, { tanggal: lalu })).alpa, baris.length - 1);
    assert.equal((await panggil('tandaiAlpaGerbang', admin, { tanggal: lalu })).alpa, 0);
    await panggil('tandaiAlpaGerbang', admin, { tanggal: '2999-01-01' }, 'failed-precondition');
    await panggil('simpanGerbang', admin, { ...m, status: 'belum' });
    baris = (await panggil('rekapGerbang', admin, { dari: lalu })).rows;
    assert.equal(baris.find((r) => r.id_siswa === 'nara').status_absensi, undefined);
    // Izin harian masuk ke sesi yang sedang berjalan, sesi baru, dan saat sesi ditutup.
    const jalan = await panggil('buatSesi', guru, { id_jadwal: await slot('tes-e'), mode: 'manual' });
    await panggil('simpanGerbang', admin, { id_siswa: 'nara', tanggal: hariIni, status: 'sakit', keterangan: 'Demam' });
    const cek = async (id_sesi, id) => (await panggil('daftarHadir', guru, { id_sesi })).rows.find((r) => r.id_siswa === id);
    assert.equal((await cek(jalan.id_sesi, 'nara')).status_absensi, 'sakit');
    assert.ok((await cek(jalan.id_sesi, 'uji')).jam_datang);
    const n = (await panggil('daftarHadir', guru, { id_sesi: jalan.id_sesi })).rows.length;
    assert.equal((await panggil('tutupSesi', guru, { id_sesi: jalan.id_sesi })).alpa, n - 1);
    const baru = await panggil('buatSesi', guru, { id_jadwal: await slot('tes-f'), mode: 'manual' });
    assert.equal((await cek(baru.id_sesi, 'nara')).keterangan, 'Demam');
    // Izin yang baru diisi setelah sesi ditutup mengganti Alpa otomatis, bukan Alpa dari guru.
    await panggil('simpanAbsensiManual', guru, { id_sesi: baru.id_sesi, id_siswa: 'rana', status: 'alpa' });
    await panggil('tutupSesi', guru, { id_sesi: baru.id_sesi });
    const izin = { id_siswa: 'rana', tanggal: hariIni, status: 'izin', keterangan: 'Acara keluarga' };
    const alpaSistem = async () => (await sql("select count(*)::int as n from absensi a join sesi_absensi s on s.id = a.id_sesi where s.tanggal = '" + hariIni + "' and s.status_sesi = 'ditutup' and a.id_siswa = 'rana' and a.status_absensi = 'alpa' and a.dicatat_oleh = 'sistem'"))[0].n;
    const harap = await alpaSistem();
    assert.ok(harap >= 1);
    await panggil('simpanGerbang', admin, { ...izin, status: 'alpa' });
    assert.equal(await alpaSistem(), harap);
    assert.equal((await panggil('simpanGerbang', admin, izin)).sesi_diubah, harap);
    assert.equal(await alpaSistem(), 0);
    const diganti = await cek(jalan.id_sesi, 'rana');
    assert.deepEqual([diganti.status_absensi, diganti.keterangan, diganti.dikunci, diganti.koreksi.dari, diganti.koreksi.oleh], ['izin', 'Acara keluarga', true, 'alpa', 'Pak Arif']);
    assert.equal((await cek(baru.id_sesi, 'rana')).status_absensi, 'alpa');
    assert.equal((await panggil('simpanGerbang', admin, izin)).sesi_diubah, 0);
    // Izin diganti sakit: pelajaran yang berasal dari gerbang ikut berubah.
    const riwayat = async () => (await sql("select count(*)::int as n from private.koreksi_absensi k join absensi a on a.id = k.id_absensi where a.id_siswa = 'rana'"))[0].n;
    const sebelumnya = await riwayat();
    const sakit = await panggil('simpanGerbang', admin, { ...izin, status: 'sakit', keterangan: 'Demam' });
    assert.deepEqual([sakit.sesi_diubah, sakit.sesi_dibatalkan], [0, 0]);
    assert.deepEqual(await cek(jalan.id_sesi, 'rana').then((r) => [r.status_absensi, r.keterangan, r.koreksi.dari]), ['sakit', 'Demam', 'izin']);
    assert.equal(await riwayat(), sebelumnya + harap);
    // Koreksi langsung pada satu pelajaran tidak lagi mengikuti gerbang.
    const tetap = (await sql("select a.id_sesi from absensi a join sesi_absensi s on s.id = a.id_sesi where a.id_siswa = 'rana' and a.dari_gerbang order by (a.id_sesi = $1), 1 limit 1", [jalan.id_sesi]))[0].id_sesi;
    if (tetap !== jalan.id_sesi) await panggil('koreksiAbsensi', admin, { id_sesi: tetap, id_siswa: 'rana', status: 'izin', keterangan: 'Surat resmi' });
    const ikut = tetap === jalan.id_sesi ? harap : harap - 1;
    // Izin dibatalkan: sesi yang ditutup kembali Alpa otomatis, sesi berjalan dikosongkan, Alpa dari guru tetap.
    const buka = await panggil('buatSesi', guru, { id_jadwal: await slot('tes-g'), mode: 'manual' });
    assert.equal((await cek(buka.id_sesi, 'rana')).status_absensi, 'sakit');
    assert.equal((await panggil('simpanGerbang', admin, { ...izin, status: 'datang', jam_datang: '00:00', keterangan: '' })).sesi_dibatalkan, ikut + 1);
    assert.equal((await cek(buka.id_sesi, 'rana')).status_absensi, undefined);
    assert.deepEqual(await cek(jalan.id_sesi, 'rana').then((r) => [r.status_absensi, r.keterangan, r.dikunci, r.koreksi.dari]), ['alpa', '', true, 'sakit']);
    if (tetap !== jalan.id_sesi) assert.equal((await cek(tetap, 'rana')).keterangan, 'Surat resmi');
    assert.equal((await cek(baru.id_sesi, 'rana')).status_absensi, 'alpa');
    // Izin lagi, guru mengisi sendiri sesi yang berjalan, lalu catatan gerbang dihapus.
    assert.equal((await panggil('simpanGerbang', admin, izin)).sesi_diubah, ikut);
    await panggil('simpanAbsensiManual', guru, { id_sesi: buka.id_sesi, id_siswa: 'rana', status: 'hadir' });
    assert.equal((await panggil('simpanGerbang', admin, { ...izin, status: 'belum' })).sesi_dibatalkan, ikut);
    assert.equal((await cek(buka.id_sesi, 'rana')).status_absensi, 'hadir');
    assert.equal((await cek(jalan.id_sesi, 'rana')).status_absensi, 'alpa');
    assert.equal((await panggil('simpanGerbang', admin, { ...izin, status: 'belum' })).sesi_dibatalkan, 0);
    await panggil('tutupSesi', guru, { id_sesi: buka.id_sesi });
    // Ringkasan beranda sama dengan daftar gerbang hari ini.
    const daftar = (await panggil('rekapGerbang', kepsek)).rows; const banyak = (f) => daftar.filter(f).length;
    const { hari_sekolah, libur, ...ringkas } = (await panggil('berandaData', kepsek)).gerbang;
    assert.equal(hari_sekolah, true); assert.equal(libur, null);
    assert.deepEqual(ringkas, { siswa: daftar.length, datang: banyak((r) => r.jam_datang), terlambat: banyak((r) => r.status_absensi === 'terlambat'),
      izin: banyak((r) => ['izin', 'sakit'].includes(r.status_absensi)), alpa: banyak((r) => r.status_absensi === 'alpa'),
      belum: banyak((r) => !r.status_absensi), pulang: banyak((r) => r.jam_pulang) });
    await panggil('hapusMaster', admin, { jenis: 'siswa', id: 'rana' }, 'failed-precondition');
    await atur("datang_mulai = '06:00', datang_tutup = '09:00', pulang_tutup = '15:00', hari_aktif = '{1,2,3,4,5,6}'");
  });
  await uji('hari libur: gerbang, sesi, dan alpa ditolak, lalu normal lagi', async () => {
    for (const t of [guru, siswa, kepsek]) for (const n of ['hariLibur', 'simpanLibur', 'hapusLibur']) await panggil(n, t, { dari: hariIni, sampai: hariIni, nama: 'x' }, 'permission-denied');
    const natal = { dari: hariIni, sampai: hariIni, nama: 'Hari Raya' };
    for (const salah of [{ nama: '' }, { nama: 'x'.repeat(81) }, { dari: '2027-02-30' }, { sampai: '2020-01-01' }, { sampai: '2099-01-01' }]) await panggil('simpanLibur', admin, { ...natal, ...salah }, 'invalid-argument');
    const lama = await sql('select * from pengaturan_gerbang');
    await sql("update pengaturan_gerbang set datang_mulai = '00:00', datang_batas = '23:59', datang_tutup = '24:00', hari_aktif = '{0,1,2,3,4,5,6}'");
    await panggil('tokenGerbang', admin, { jenis: 'datang' });
    const catatan = await sql('select * from absensi_harian where tanggal = $1 order by id', [hariIni]);
    const alpa = catatan.filter((r) => r.status_absensi === 'alpa').length;
    assert.deepEqual(await panggil('simpanLibur', admin, natal), { alpa, dihapus: 0 });
    assert.match((await panggil('tokenGerbang', admin, { jenis: 'datang' }, 'failed-precondition')).message, /Hari Raya/);
    await panggil('pindaiGerbang', siswa, { gerbang: 'datang', token: 'x' }, 'failed-precondition');
    await panggil('tandaiAlpaGerbang', admin, { tanggal: hariIni }, 'failed-precondition');
    const libur = await slot('tes-libur');
    await panggil('buatSesi', guru, { id_jadwal: libur, mode: 'manual' }, 'failed-precondition');
    for (const t of [guru, siswa]) assert.equal((await panggil('jadwalSaya', t)).libur, 'Hari Raya');
    assert.equal((await panggil('rekapGerbang', kepsek)).libur, 'Hari Raya');
    const g = (await panggil('berandaData', kepsek)).gerbang;
    assert.deepEqual([g.hari_sekolah, g.libur], [false, 'Hari Raya']);
    // Alpa yang telanjur ada hanya dihapus bila diminta. Catatan lain tetap.
    await sql("insert into absensi_harian(id, tanggal, id_siswa, id_kelas, status_absensi, dicatat_oleh) select '2026-11-03_' || id, '2026-11-03', id, id_kelas, case when id = 'nara' then 'izin' else 'alpa' end, 'admin' from siswa where id in ('nara','rana')");
    const cuti = { dari: '2026-11-02', sampai: '2026-11-05', nama: 'Libur ujian' };
    assert.deepEqual(await panggil('simpanLibur', admin, cuti), { alpa: 1, dihapus: 0 });
    assert.deepEqual(await panggil('simpanLibur', admin, { ...cuti, hapus_alpa: true }), { alpa: 0, dihapus: 1 });
    assert.equal((await sql("delete from absensi_harian where tanggal = '2026-11-03' returning id")).length, 1);
    // Rentang ditampilkan utuh, dan terpisah bila satu hari di tengahnya dihapus.
    assert.deepEqual((await panggil('hariLibur', admin)).rows, [natal, cuti].sort((x, y) => y.dari.localeCompare(x.dari)));
    assert.equal((await panggil('hapusLibur', admin, { dari: '2026-11-03', sampai: '2026-11-03' })).jumlah, 1);
    assert.equal((await panggil('hariLibur', admin)).rows.filter((r) => r.nama === 'Libur ujian').length, 2);
    await panggil('hapusLibur', admin, { dari: hariIni, sampai: hariIni });
    await panggil('tokenGerbang', admin, { jenis: 'datang' });
    await panggil('tutupSesi', guru, { id_sesi: (await panggil('buatSesi', guru, { id_jadwal: libur, mode: 'manual' })).id_sesi });
    assert.deepEqual(await sql('select * from absensi_harian where tanggal = $1 order by id', [hariIni]), catatan);
    await sql('update pengaturan_gerbang set datang_mulai = $1, datang_batas = $2, datang_tutup = $3, hari_aktif = $4', [lama[0].datang_mulai, lama[0].datang_batas, lama[0].datang_tutup, lama[0].hari_aktif]);
  });
  await uji('pantauan sesi: pelajaran tanpa absensi terlihat', async () => {
    for (const t of [guru, siswa]) await panggil('pantauSesi', t, {}, 'permission-denied');
    for (const tanggal of ['2099-01-01', '2020-01-01', 'x']) await panggil('pantauSesi', admin, { tanggal }, 'invalid-argument');
    const [{ kemarin, dow }] = await sql("select ($1::date - 1)::text kemarin, extract(dow from $1::date - 1)::int dow", [hariIni]);
    const lihat = async (tanggal) => (await panggil('pantauSesi', kepsek, { tanggal })).rows.filter((r) => r.jam_mulai.startsWith('05:') && !r.id_sesi?.startsWith('contoh-'));
    // Kemarin: satu jadwal mingguan tanpa sesi, satu dengan sesi, dan satu sesi yang jadwalnya sudah diganti ID baru.
    await sql(`insert into jadwal(id, id_kelas, id_guru, id_mapel, hari, tanggal_jadwal, jam_mulai, jam_selesai) values
      ('pantau-a', 'uji', 'guru-b', 'bahasa', $1::int, null, '05:00', '05:20'), ('pantau-b', 'uji', 'guru-b', 'bahasa', $1::int, null, '05:20', '05:40'),
      ('pantau-c', 'uji', 'guru-b', 'bahasa', $1::int, null, '05:40', '05:59'), ('pantau-lain', 'uji', 'guru-b', 'bahasa', ($1::int + 1) % 7, null, '05:00', '05:20')`, [dow]);
    await sql(`insert into sesi_absensi(id, id_kelas, id_guru, id_mapel, tanggal, jam_dibuka, batas_tepat_waktu, jam_ditutup, status_sesi)
      select i, 'uji', 'guru-b', 'bahasa', $1::date, private.pada($1::date, j), private.pada($1::date, j), private.pada($1::date, '05:59'), 'ditutup'
      from (values ('pantau-b_' || $1, '05:21'), ('jadwal-lama_' || $1, '05:41'), ('pantau-yatim', '05:10')) v(i, j)`, [kemarin]);
    await sql("update sesi_absensi set id_kelas = 'xi-b' where id = 'pantau-yatim'");
    await sql("insert into absensi(id, id_sesi, id_siswa, status_absensi, dicatat_oleh) values ('p1', 'pantau-b_' || $1, 'nara', 'terlambat', 'guru'), ('p2', 'pantau-b_' || $1, 'rana', 'alpa', 'sistem')", [kemarin]);
    const inti = (r) => [r.jam_mulai, r.status, r.id_sesi, r.hadir, r.jumlah];
    assert.deepEqual((await lihat(kemarin)).map(inti), [
      ['05:00', 'kosong', null, 0, 0], ['05:10', 'selesai', 'pantau-yatim', 0, 0],
      ['05:20', 'selesai', 'pantau-b_' + kemarin, 1, 2], ['05:40', 'selesai', 'jadwal-lama_' + kemarin, 0, 0]]);
    // Hari libur tidak menghitung jadwal yang kosong.
    await panggil('simpanLibur', admin, { dari: kemarin, sampai: kemarin, nama: 'Libur uji' });
    assert.deepEqual((await lihat(kemarin)).map((r) => r.status), ['selesai', 'selesai', 'selesai']);
    await panggil('hapusLibur', admin, { dari: kemarin, sampai: kemarin });
    // Hari ini: belum dibuka, berjalan, lalu selesai. Beranda memakai hitungan yang sama.
    await slot('pantau-hari'); await sql("update jadwal set id_mapel = 'bahasa' where id = 'pantau-hari'");
    const cari = async () => (await panggil('pantauSesi', admin)).rows;
    const sebelum = (await cari()).filter((r) => r.status === 'belum_dibuka').length;
    assert.ok(sebelum >= 1);
    const p = (await panggil('berandaData', kepsek)).pelajaran; const semua = await cari();
    assert.deepEqual(p, { jumlah: semua.length, kosong: semua.filter((r) => r.status === 'kosong').length, belum_dibuka: sebelum });
    const sesi = (await panggil('buatSesi', guru, { id_jadwal: 'pantau-hari', mode: 'manual' })).id_sesi;
    const status = async () => (await cari()).find((r) => r.id_sesi === sesi).status;
    assert.equal(await status(), 'berjalan');
    await panggil('tutupSesi', guru, { id_sesi: sesi });
    assert.equal(await status(), 'selesai');
    await sql("delete from absensi where id in ('p1', 'p2')");
    await sql("delete from sesi_absensi where id like 'pantau-b%' or id like 'jadwal-lama%' or id = 'pantau-yatim'");
    await sql("delete from jadwal where id in ('pantau-a', 'pantau-b', 'pantau-c', 'pantau-lain')");
  });
  await uji('absensi susulan: hak, batas, isi lengkap, dan izin gerbang', async () => {
    const [{ kemarin, lama, tua, dow }] = await sql("select ($1::date - 1)::text kemarin, ($1::date - 8)::text lama, ($1::date - 32)::text tua, extract(dow from $1::date - 1)::int dow", [hariIni]);
    await sql(`insert into jadwal(id, id_kelas, id_guru, id_mapel, hari, tanggal_jadwal, jam_mulai, jam_selesai) values
      ('susul', 'uji', 'uji', 'bahasa', $1::int, null, '05:20', '05:40'), ('susul-lama', 'uji', 'uji', 'bahasa', 0, $2::date, '05:20', '05:40'),
      ('susul-tua', 'uji', 'uji', 'bahasa', 0, $3::date, '05:20', '05:40')`, [dow, lama, tua]);
    await slot('susul-kini'); await sql("update jadwal set id_mapel = 'bahasa' where id = 'susul-kini'");
    const p = { id_jadwal: 'susul', tanggal: kemarin };
    for (const t of [siswa, kepsek, guru2]) for (const f of ['siapkanSusulan', 'simpanSusulan']) await panggil(f, t, { ...p, rows: [{}] }, 'permission-denied');
    await panggil('siapkanSusulan', guru, { ...p, tanggal: '2099-01-01' }, 'invalid-argument');
    await panggil('siapkanSusulan', guru, { ...p, tanggal: hariIni }, 'failed-precondition'); // Bukan hari jadwalnya.
    await panggil('siapkanSusulan', guru, { id_jadwal: 'susul-kini', tanggal: hariIni }, 'failed-precondition'); // Belum selesai.
    await panggil('siapkanSusulan', guru, { id_jadwal: 'susul-lama', tanggal: lama }, 'failed-precondition');
    assert.ok((await panggil('siapkanSusulan', admin, { id_jadwal: 'susul-lama', tanggal: lama })).rows.length);
    await panggil('siapkanSusulan', admin, { id_jadwal: 'susul-tua', tanggal: tua }, 'failed-precondition');
    const terlewat = async () => (await panggil('jadwalSaya', guru)).terlewat.filter((r) => r.id_jadwal.startsWith('susul')).map((r) => [r.id_jadwal, r.tanggal]);
    assert.deepEqual(await terlewat(), [['susul', kemarin]]);
    assert.equal((await panggil('jadwalSaya', siswa)).terlewat, null);
    await panggil('simpanLibur', admin, { dari: kemarin, sampai: kemarin, nama: 'Libur uji' });
    await panggil('siapkanSusulan', guru, p, 'failed-precondition');
    assert.deepEqual(await terlewat(), []);
    await panggil('hapusLibur', admin, { dari: kemarin, sampai: kemarin });

    // Izin gerbang terisi lebih dulu dan tetap mengikuti gerbang.
    const [gerbangLama] = await sql("select to_jsonb(h) as h from absensi_harian h where tanggal = $1 and id_siswa = 'rana'", [kemarin]);
    await sql("delete from absensi_harian where tanggal = $1 and id_siswa = 'rana'", [kemarin]);
    await panggil('simpanGerbang', admin, { id_siswa: 'rana', tanggal: kemarin, status: 'sakit', keterangan: 'Demam' });
    const siap = await panggil('siapkanSusulan', guru, p);
    assert.deepEqual(siap.rows.filter((r) => r.status).map((r) => [r.id_siswa, r.status, r.keterangan]), [['rana', 'sakit', 'Demam']]);
    const isi = siap.rows.map((r) => ({ id_siswa: r.id_siswa, status: r.status ?? (r.id_siswa === 'uji' ? 'alpa' : 'hadir'), keterangan: r.keterangan }));
    await panggil('simpanSusulan', guru, p, 'invalid-argument');
    await panggil('simpanSusulan', guru, { ...p, rows: ['x'] }, 'invalid-argument');
    await panggil('simpanSusulan', guru, { ...p, rows: isi.slice(1) }, 'failed-precondition');
    await panggil('simpanSusulan', guru, { ...p, rows: [...isi, isi[0]] }, 'failed-precondition');
    await panggil('simpanSusulan', guru, { ...p, rows: isi.map((r) => ({ ...r, id_siswa: r.id_siswa === 'nara' ? 'sari' : r.id_siswa })) }, 'failed-precondition');
    await panggil('simpanSusulan', guru, { ...p, rows: isi.map((r) => ({ ...r, status: 'izin', keterangan: ' ' })) }, 'invalid-argument');
    assert.equal((await sql("select 1 from sesi_absensi where id_jadwal = 'susul'")).length, 0);
    const sesi = (await panggil('simpanSusulan', guru, { ...p, rows: isi })).id_sesi;
    await panggil('simpanSusulan', admin, { ...p, rows: isi }, 'already-exists');
    assert.deepEqual(await terlewat(), []);
    const hasil = await panggil('daftarHadir', guru, { id_sesi: sesi });
    assert.deepEqual([hasil.session.status_sesi, hasil.session.susulan, hasil.bisa_dikoreksi, hasil.rows.length], ['ditutup', 'Bu Rani', true, isi.length]);
    assert.deepEqual(await sql("select id_siswa from absensi where id_sesi = $1 and dari_gerbang", [sesi]), [{ id_siswa: 'rana' }]);
    assert.ok((await panggil('notifikasiSaya', siswa)).rows.some((n) => n.isi.includes('(absensi susulan)')));
    const rekap = await panggil('rekapAbsensi', admin, { dari: kemarin, sampai: kemarin });
    assert.equal(rekap.catatan.filter((c) => c[0] === sesi).length, isi.length);
    assert.equal(rekap.sesi[sesi].susulan, 'Bu Rani');
    // Admin mengisi pelajaran yang sudah lewat batas guru, dan guru diberi tahu.
    await panggil('simpanSusulan', admin, { id_jadwal: 'susul-lama', tanggal: lama, rows: isi.map((r) => ({ ...r, status: 'hadir' })) });
    assert.ok((await panggil('notifikasiSaya', guru)).rows.some((n) => n.judul === 'Absensi susulan diisi admin'));
    await panggil('simpanGerbang', admin, { id_siswa: 'rana', tanggal: kemarin, status: 'belum' });
    assert.equal((await sql("select status_absensi from absensi where id_sesi = $1 and id_siswa = 'rana'", [sesi]))[0].status_absensi, 'alpa');
    if (gerbangLama) await sql('insert into absensi_harian select * from jsonb_populate_record(null::absensi_harian, $1)', [JSON.stringify(gerbangLama.h)]);
    await sql("delete from private.koreksi_absensi where id_absensi like 'susul%'");
    await sql("delete from absensi where id_sesi like 'susul%'"); await sql("delete from sesi_absensi where id like 'susul%'"); await sql("delete from jadwal where id like 'susul%'");
  });
  await uji('izin beberapa hari: lewati libur, jangan timpa yang datang, bisa dibatalkan', async () => {
    const h = async (n) => (await sql('select ($1::date + $2::int)::text t', [hariIni, n]))[0].t;
    const [t1, t2, t3, t4, jauh] = [await h(1), await h(2), await h(3), await h(4), await h(32)];
    const [{ hari_aktif }] = await sql('select hari_aktif from pengaturan_gerbang');
    await sql("update pengaturan_gerbang set hari_aktif = '{0,1,2,3,4,5,6}'");
    await sql("insert into siswa(id, nisn, nama_siswa, jenis_kelamin, id_kelas) values ('izin', '8100000009', 'Siswa Izin', 'P', 'uji')");
    const i = { id_siswa: 'izin', dari: hariIni, sampai: t3, status: 'sakit', keterangan: 'Tifus' };
    for (const t of [guru, siswa, kepsek]) await panggil('simpanIzin', t, i, 'permission-denied');
    for (const salah of [{ status: 'alpa' }, { keterangan: ' ' }, { sampai: '2020-01-01' }, { sampai: jauh }, { dari: t1, sampai: jauh }]) await panggil('simpanIzin', admin, { ...i, ...salah }, 'invalid-argument');
    const catatan = async () => (await sql("select tanggal::text t, status_absensi s from absensi_harian where id_siswa = 'izin' order by tanggal")).map((r) => [r.t, r.s]);
    assert.deepEqual(await catatan(), []); // Rentang yang gagal batal seluruhnya.
    await panggil('simpanGerbang', admin, { id_siswa: 'izin', tanggal: t1, status: 'alpa' }, 'invalid-argument');
    await panggil('simpanLibur', admin, { dari: t2, sampai: t2, nama: 'Libur uji' });
    await sql("insert into absensi_harian(id, tanggal, id_siswa, id_kelas, status_absensi, jam_datang, dicatat_oleh) values ('uji-datang', $1::date, 'izin', 'uji', 'hadir', now(), 'siswa')", [t3]);
    assert.deepEqual(await panggil('simpanIzin', admin, { ...i, sampai: t4 }), { hari: 3, dilewati: 1, sesi_diubah: 0, sesi_dibatalkan: 0 });
    assert.deepEqual(await catatan(), [[hariIni, 'sakit'], [t1, 'sakit'], [t3, 'hadir'], [t4, 'sakit']]);
    await panggil('simpanIzin', admin, { ...i, dari: t2, sampai: t2 }, 'failed-precondition');
    // Libur yang baru ditambahkan menggugurkan izin yang dicatat lebih dulu.
    await panggil('simpanLibur', admin, { dari: t4, sampai: t4, nama: 'Libur uji' });
    assert.equal((await catatan()).length, 3);
    await panggil('hapusLibur', admin, { dari: t2, sampai: t4 });
    await panggil('simpanIzin', admin, { ...i, dari: t4, sampai: t4 });
    await sql("update siswa set id_kelas = 'xi-b' where id = 'izin'");
    assert.deepEqual((await sql("select id_kelas k from absensi_harian where id_siswa = 'izin' order by tanggal")).map((r) => r.k), ['uji', 'xi-b', 'xi-b', 'xi-b']);
    assert.equal((await panggil('simpanIzin', admin, { ...i, dari: t1, sampai: t4, status: 'belum' })).hari, 2);
    assert.deepEqual(await catatan(), [[hariIni, 'sakit'], [t3, 'hadir']]);
    await panggil('simpanIzin', admin, { ...i, dari: t1, sampai: t4, status: 'belum' }, 'failed-precondition');
    await panggil('simpanIzin', admin, { ...i, dari: t1, sampai: t2 });
    await panggil('statusSiswa', admin, { id: 'izin', status: 'keluar' });
    assert.deepEqual(await catatan(), [[hariIni, 'sakit']]);
    await sql("delete from absensi_harian where id_siswa = 'izin'"); await sql("delete from siswa where id = 'izin'");
    await sql('update pengaturan_gerbang set hari_aktif = $1', [hari_aktif]);
  });
  await uji('siswa lulus atau keluar: hilang dari absensi baru, tetap ada di riwayat', async () => {
    await sql(`insert into siswa(id, nisn, nama_siswa, jenis_kelamin, id_kelas) values ('pergi', '8100000001', 'Siswa Pergi', 'L', 'uji')`);
    const jam = await sql('select datang_mulai, datang_tutup, hari_aktif from pengaturan_gerbang');
    const id = async (slotId) => (await panggil('buatSesi', guru, { id_jadwal: await slot(slotId), mode: 'manual' })).id_sesi;
    const isi = async (sesi) => (await panggil('daftarHadir', guru, { id_sesi: sesi })).rows.map((r) => r.id_siswa);
    const lama = await id('status-a');
    await panggil('tutupSesi', guru, { id_sesi: lama });
    const jumlah = (await panggil('berandaData', admin)).totals[0];
    const kelas = async () => (await panggil('dataMaster', admin, { jenis: 'kelas' })).rows.find((k) => k.id === 'uji').jumlah_siswa;
    const awal = await kelas();
    for (const t of [guru, siswa, kepsek]) await panggil('statusSiswa', t, { id: 'pergi', status: 'lulus' }, 'permission-denied');
    await panggil('statusSiswa', admin, { id: 'pergi', status: 'hilang' }, 'invalid-argument');
    await panggil('statusSiswa', admin, { id: 'tidak-ada', status: 'lulus' }, 'not-found');
    await panggil('statusSiswa', admin, { id: 'pergi', status: 'lulus' });
    assert.equal((await panggil('berandaData', admin)).totals[0], jumlah - 1);
    assert.equal(await kelas(), awal - 1);
    const cari = async (status_siswa) => (await panggil('dataMaster', admin, { jenis: 'siswa', cari: '8100000001', status_siswa })).rows.length;
    assert.deepEqual([await cari(), await cari('aktif'), await cari('lulus'), await cari('keluar'), await cari('semua')], [0, 0, 1, 0, 1]);
    assert.ok((await isi(lama)).includes('pergi'));
    assert.equal((await panggil('rekapAbsensi', admin, { siswa: 'pergi' })).catatan.length, 1);
    const baru = await id('status-b');
    assert.ok(!(await isi(baru)).includes('pergi'));
    await panggil('simpanAbsensiManual', guru, { id_sesi: baru, id_siswa: 'pergi', status: 'hadir' }, 'not-found');
    await panggil('tutupSesi', guru, { id_sesi: baru });
    assert.equal((await sql("select 1 from absensi where id_siswa = 'pergi'")).length, 1);
    await panggil('koreksiAbsensi', admin, { id_sesi: lama, id_siswa: 'pergi', status: 'hadir', keterangan: 'Salah catat' });
    // Gerbang: tidak tampil, tidak ditandai alpa, dan tidak dapat dicatat baru.
    assert.ok(!(await panggil('rekapGerbang', admin)).rows.some((r) => r.id_siswa === 'pergi'));
    await panggil('simpanGerbang', admin, { id_siswa: 'pergi', tanggal: hariIni, status: 'izin', keterangan: 'Uji' }, 'failed-precondition');
    await sql("update pengaturan_gerbang set datang_mulai = '00:00', datang_tutup = '00:00', hari_aktif = '{0,1,2,3,4,5,6}'");
    await panggil('tandaiAlpaGerbang', admin, { tanggal: hariIni });
    assert.equal((await sql("select 1 from absensi_harian where id_siswa = 'pergi'")).length, 0);
    await sql('update pengaturan_gerbang set datang_mulai = $1, datang_tutup = $2, hari_aktif = $3', [jam[0].datang_mulai, jam[0].datang_tutup, jam[0].hari_aktif]);
    // Akun siswa yang lulus masih bisa melihat riwayat, tetapi tidak bisa absen.
    await panggil('statusSiswa', admin, { id: 'uji', status: 'keluar' });
    assert.ok((await panggil('rekapAbsensi', siswa)).catatan.length);
    assert.equal((await panggil('jadwalSaya', siswa)).rows.length, 0);
    for (const n of ['validasiQr', 'konfirmasiAbsensi']) await panggil(n, siswa, { id_sesi: baru, token: 'x' }, 'permission-denied');
    await panggil('pindaiGerbang', siswa, { gerbang: 'datang', token: 'x' }, 'permission-denied');
    for (const i of ['uji', 'pergi']) await panggil('statusSiswa', admin, { id: i, status: 'aktif' });
    assert.ok((await panggil('jadwalSaya', siswa)).rows.length);
    assert.equal(await kelas(), awal);
    assert.match((await panggil('hapusMaster', admin, { jenis: 'siswa', id: 'pergi' }, 'failed-precondition')).message, /lulus atau keluar/);
  });
  await uji('naik kelas: semua kelas sekaligus, aman diulang, batal utuh bila gagal', async () => {
    await sql("insert into kelas(id, nama_kelas, jurusan, tingkat) values ('n10','N10','IPA','X'), ('n11','N11','IPA','XI'), ('n12','N12','IPA','XII')");
    await sql(`insert into siswa(id, nisn, nama_siswa, jenis_kelamin, id_kelas) select 'n' || i, (8200000000 + i)::text, 'Naik ' || i, 'L',
      (array['n10','n11','n12'])[(i - 1) / 2 + 1] from generate_series(1, 6) i`);
    const letak = async () => (await sql("select id_kelas || ':' || status_siswa as x from siswa where id ~ '^n[1-6]$' order by id")).map((r) => r.x);
    const awal = await letak();
    const x = { dari: 'n10', ke: 'n11', siswa: ['n1'] }; // n2 tinggal kelas
    const xi = { dari: 'n11', ke: 'n12', siswa: ['n3', 'n4'] };
    const xii = { dari: 'n12', lulus: true, siswa: ['n5', 'n6'] };
    for (const t of [guru, siswa, kepsek]) await panggil('naikKelas', t, { pindah: [x] }, 'permission-denied');
    for (const pindah of [undefined, [], [{ ...x, siswa: [] }], [{ ...x, ke: undefined }], [{ ...x, ke: 'n10' }], [x, { ...x, ke: 'tidak-ada', siswa: ['n2'] }]]) {
      await panggil('naikKelas', admin, { pindah }, 'invalid-argument');
    }
    await panggil('naikKelas', admin, { pindah: [x, { ...xi, siswa: ['n3', 'n1'] }] }, 'invalid-argument');
    await panggil('naikKelas', admin, { pindah: [x, { ...xi, siswa: ['n3', 'n5'] }] }, 'failed-precondition');
    assert.deepEqual(await letak(), awal);
    assert.deepEqual(await panggil('naikKelas', admin, { pindah: [x, xi, xii] }), { naik: 3, lulus: 2 });
    const hasil = ['n11:aktif', 'n10:aktif', 'n12:aktif', 'n12:aktif', 'n12:lulus', 'n12:lulus'];
    assert.deepEqual(await letak(), hasil);
    await panggil('naikKelas', admin, { pindah: [x, xi, xii] }, 'failed-precondition');
    assert.deepEqual(await letak(), hasil);
    // Ditolak selama ada sesi absensi yang masih berjalan di kelas itu.
    const sesi = (await panggil('buatSesi', guru, { id_jadwal: await slot('naik-a', 'n11'), mode: 'manual' })).id_sesi;
    await panggil('naikKelas', admin, { pindah: [{ dari: 'n10', ke: 'n11', siswa: ['n2'] }] }, 'failed-precondition');
    await panggil('tutupSesi', guru, { id_sesi: sesi });
    await panggil('naikKelas', admin, { pindah: [{ dari: 'n10', ke: 'n11', siswa: ['n2'] }] });
  });
  await uji('hapus jadwal: riwayat tetap utuh, sesi berjalan ditolak', async () => {
    const catatan = async () => (await sql('select count(*)::int as n, count(distinct id_sesi)::int as s from absensi'))[0];
    const jumlah = async (kelas) => (await sql('select count(*)::int as n from jadwal where $1::text is null or id_kelas = $1', [kelas ?? null]))[0].n;
    const sesi = (await panggil('buatSesi', guru, { id_jadwal: await slot('hapus-a'), mode: 'manual' })).id_sesi;
    for (const t of [guru, siswa, kepsek]) await panggil('kosongkanJadwal', t, {}, 'permission-denied');
    await panggil('hapusMaster', admin, { jenis: 'jadwal', id: 'hapus-a' }, 'failed-precondition');
    await panggil('kosongkanJadwal', admin, { jumlah: await jumlah() }, 'failed-precondition');
    await panggil('tutupSesi', guru, { id_sesi: sesi });
    const awal = await catatan(); const rekap = async () => (await panggil('rekapAbsensi', admin, { siswa: 'uji' })).catatan;
    const filter = await panggil('filterRekap', guru);
    await panggil('hapusMaster', admin, { jenis: 'jadwal', id: 'hapus-a' });
    await panggil('hapusMaster', admin, { jenis: 'jadwal', id: 'hapus-a' }, 'not-found');
    assert.equal((await sql('select id_jadwal from sesi_absensi where id = $1', [sesi]))[0].id_jadwal, null);
    await panggil('koreksiAbsensi', admin, { id_sesi: sesi, id_siswa: 'uji', status: 'hadir', keterangan: 'Salah catat' });
    await panggil('koreksiAbsensi', admin, { id_sesi: sesi, id_siswa: 'uji', status: 'alpa', keterangan: 'Dikembalikan' });
    const sebelum = await rekap();
    // Satu kelas dulu. Tanpa jumlah hanya menghitung, dan jumlah yang usang ditolak.
    const lain = await jumlah('xi-b'); const satu = await jumlah('uji');
    assert.deepEqual(await panggil('kosongkanJadwal', admin, { kelas: 'uji' }), { jumlah: satu });
    await panggil('kosongkanJadwal', admin, { kelas: 'uji', jumlah: satu + 1 }, 'failed-precondition');
    assert.equal(await jumlah('uji'), satu);
    assert.deepEqual(await panggil('kosongkanJadwal', admin, { kelas: 'uji', jumlah: satu }), { jumlah: satu });
    assert.deepEqual([await jumlah('uji'), await jumlah('xi-b')], [0, lain]);
    const semua = await jumlah();
    assert.deepEqual(await panggil('kosongkanJadwal', admin, { jumlah: semua }), { jumlah: semua });
    assert.equal(await jumlah(), 0);
    assert.deepEqual(await catatan(), awal);
    assert.deepEqual(await rekap(), sebelum);
    // Impor jadwal semester baru: satu baris salah membatalkan semuanya.
    const b = (baris, isi) => ({ baris, hari: '1', jam_mulai: '07:00', jam_selesai: '08:00', id_kelas: 'uji', id_mapel: 'matematika', id_guru: 'uji', ...isi });
    const baik = [b(2), b(3, { jam_mulai: '08:00', jam_selesai: '09:00' }), b(5, { hari: undefined, tanggal_jadwal: '2027-01-05' })];
    for (const t of [guru, siswa, kepsek]) await panggil('imporJadwal', t, { rows: baik }, 'permission-denied');
    for (const rows of [undefined, [], Array(501).fill(b(2)), [null]]) await panggil('imporJadwal', admin, { rows }, 'invalid-argument');
    for (const [salah, kode, pola] of [
      [b(9, { jam_mulai: '07:30', jam_selesai: '08:30' }), 'already-exists', /^Baris 9: Jadwal bentrok pada 07:00–08:00/],
      [b(9, { hari: '3', id_mapel: 'bahasa' }), 'invalid-argument', /^Baris 9: Guru ini tidak mengampu/],
      [b(9, { hari: '3', id_kelas: 'tidak-ada' }), 'invalid-argument', /^Baris 9: Data pilihan/],
      [b(9, { hari: '7' }), 'invalid-argument', /^Baris 9: Pilih hari/],
    ]) assert.match((await panggil('imporJadwal', admin, { rows: [...baik, salah] }, kode)).message, pola);
    assert.equal(await jumlah(), 0);
    assert.deepEqual(await panggil('imporJadwal', admin, { rows: baik }), { jumlah: 3 });
    await panggil('imporJadwal', admin, { rows: baik }, 'already-exists');
    assert.equal(await jumlah(), 3);
    // Filter rekap guru tetap memuat kelas dan mapel yang pernah diajar.
    const f = await panggil('filterRekap', guru);
    assert.ok(f.kelas.some((k) => k.id === 'uji') && f.mapel.some((m) => m.id === 'matematika'));
    assert.ok(f.kelas.length <= filter.kelas.length);
  });
  await uji('impor besar dan akun massal', async () => {
    const rows = Array.from({ length: 500 }, (_, i) => ({ nisn: String(8300000000 + i), nama_siswa: 'Impor ' + i, id_kelas: 'x-ipa', jenis_kelamin: 'L' }));
    await panggil('imporSiswa', admin, { rows: [...rows, { ...rows[0], nisn: '8300000999' }] }, 'invalid-argument');
    assert.equal((await panggil('imporSiswa', admin, { rows })).jumlah, 500);
    assert.match((await panggil('imporSiswa', admin, { rows: [{ ...rows[0], nisn: '8300000998', id_kelas: 'salah' }] }, 'invalid-argument')).message, /Kelas tidak ditemukan/);
    const akun = rows.slice(0, 20).map((r) => ({ profil: 'nisn_' + r.nisn, username: r.nisn, nama: r.nama_siswa, password: 'sandi' + r.nisn }));
    for (const t of [guru, siswa, kepsek]) await panggil('buatAkunMassal', t, { role: 'siswa', akun }, 'permission-denied');
    for (const data of [{ role: 'admin', akun }, { role: 'siswa', akun: [] }, { role: 'siswa', akun: [...akun, akun[0]] }, { role: 'siswa' }]) {
      await panggil('buatAkunMassal', admin, data, 'invalid-argument');
    }
    const [{ n }] = await sql('select count(*)::int as n from notifikasi');
    // Satu baris yang gagal tidak menggagalkan baris lain dan tidak meninggalkan akun.
    const campur = [...akun.slice(0, 18), { ...akun[18], profil: 'uji' }, { ...akun[19], username: 'a b' }];
    const { hasil } = await panggil('buatAkunMassal', admin, { role: 'siswa', akun: campur });
    assert.deepEqual(hasil.map((h) => h.profil), campur.map((a) => a.profil));
    assert.deepEqual(hasil.map((h) => h.ok), [...Array(18).fill(true), false, false]);
    assert.match(hasil[18].pesan, /sudah terhubung/);
    assert.equal((await sql("select 1 from auth.users where email like $1", [akun[18].username + '%'])).length, 0);
    assert.equal((await sql('select count(*)::int as n from notifikasi'))[0].n, n);
    const masuk = await panggil('profilSaya', await login(akun[0].username, akun[0].password));
    assert.deepEqual([masuk.nama, masuk.kelas], ['Impor 0', 'X IPA']);
    const ulang = await panggil('buatAkunMassal', admin, { role: 'siswa', akun: akun.slice(0, 1) });
    assert.equal(ulang.hasil[0].ok, false);
    await login(akun[0].username, akun[0].password);
    // Kunci lama tetap dipakai bila kunci baru belum tersedia di proyek.
    s.kunciLama = true;
    assert.equal((await panggil('buatAkunMassal', admin, { role: 'siswa', akun: akun.slice(19) })).hasil[0].ok, true);
    s.kunciLama = false;
    await sql("delete from users where username like '83000%'");
    await sql("delete from siswa where nisn like '83000%'");
  });
  await uji('skema aman dijalankan ulang dan data tetap', async () => {
    const [{ n }] = await sql('select count(*)::int as n from absensi');
    await s.db.exec(s.sql);
    assert.equal((await sql('select count(*)::int as n from absensi'))[0].n, n);
    assert.equal((await minta('/rest/v1/siswa', admin)).status, 403);
  });
  await uji('data sebesar satu semester: 210 siswa, sekitar 160 ribu catatan', async () => {
    await sql(`insert into siswa(id, nisn, nama_siswa, jenis_kelamin, id_kelas)
      select 'besar-' || i, (7000000000 + i)::text, 'Siswa ' || i, 'L', (array['uji','xi-b','x-ipa','x-ips','xii-ipa','xii-ips'])[i % 6 + 1] from generate_series(1, 210) i`);
    await sql(`insert into sesi_absensi(id, id_kelas, id_guru, id_mapel, tanggal, jam_dibuka, batas_tepat_waktu, jam_ditutup, status_sesi)
      select 'besar-' || k.id || '-' || h || '-' || j, k.id, 'guru-b', 'bahasa', $1::date - h, now() - h * interval '1 day', now(), now(), 'ditutup'
      from kelas k, generate_series(1, 130) h, generate_series(1, 6) j where k.nama_kelas <> 'Kelas uji'`, [hariIni]);
    await sql(`insert into absensi(id, id_sesi, id_siswa, status_absensi, dicatat_oleh, dikunci) select s.id || '_' || w.id, s.id, w.id, 'hadir', 'sistem', true
      from sesi_absensi s join siswa w on w.id_kelas = s.id_kelas and w.id like 'besar-%' where s.id like 'besar-%'`);
    await s.db.exec('analyze');
    const mundur = (n) => new Date(Date.parse(hariIni) - n * 86400000).toISOString().slice(0, 10);
    const waktu = async (label, nama, token, data) => {
      const awal = Date.now(); const hasil = await panggil(nama, token, data);
      const ms = Date.now() - awal;
      console.log(`        ${label}: ${ms} ms, ${Math.round(JSON.stringify(hasil).length / 1024)} KB`);
      assert.ok(ms < 8000, label);
      return hasil;
    };
    await waktu('beranda', 'berandaData', kepsek);
    await waktu('ringkasan semester', 'ringkasanAbsensi', kepsek, { dari: mundur(130) });
    const bulan = await waktu('rekap sebulan semua kelas', 'rekapAbsensi', admin, { dari: mundur(30) });
    assert.ok(bulan.catatan.length > 37000);
    await waktu('rekap semester satu kelas', 'rekapAbsensi', admin, { dari: mundur(130), kelas: 'uji' });
    await panggil('rekapAbsensi', admin, { dari: mundur(130) }, 'resource-exhausted');
    const semester = await waktu('ringkasan siswa semester semua kelas', 'rekapAbsensi', admin, { dari: mundur(130), ringkas: true });
    assert.ok(semester.ringkas.reduce((n, r) => n + r.n, 0) > 150000);
  });
  await uji('impor guru: mapel, wali kelas, NIP ganda, dan batal utuh', async () => {
    const b = (baris, isi) => ({ baris, nip: 'IMPOR-' + baris, nama_guru: 'Guru ' + baris, no_hp: '', wali_kelas_id_kelas: '', id_mapel_1: 'bahasa', id_mapel_2: '', ...isi });
    const baik = [b(2), b(3, { wali_kelas_id_kelas: 'uji', id_mapel_2: 'matematika' })];
    for (const t of [guru, siswa, kepsek]) await panggil('imporGuru', t, { rows: baik }, 'permission-denied');
    for (const rows of [undefined, [], [null]]) await panggil('imporGuru', admin, { rows }, 'invalid-argument');
    for (const [salah, kode, pola] of [
      [b(7, { nip: 'IMPOR-2' }), 'already-exists', /^Baris 7: /],
      [b(7, { id_mapel_1: '' }), 'invalid-argument', /^Baris 7: Pilih mata pelajaran utama/],
      [b(7, { id_mapel_2: 'bahasa' }), 'invalid-argument', /^Baris 7: Mata pelajaran kedua/],
      [b(7, { wali_kelas_id_kelas: 'tidak-ada' }), 'invalid-argument', /^Baris 7: /],
      [b(7, { nama_guru: '' }), 'invalid-argument', /^Baris 7: /],
    ]) assert.match((await panggil('imporGuru', admin, { rows: [...baik, salah] }, kode)).message, pola);
    assert.equal((await sql("select 1 from guru where nip like 'IMPOR-%'")).length, 0);
    assert.deepEqual(await panggil('imporGuru', admin, { rows: baik }), { jumlah: 2 });
    assert.deepEqual(await sql("select nama_guru, no_hp, wali_kelas_id_kelas w, id_mapel_1 a, id_mapel_2 b, uid from guru where nip = 'IMPOR-2'"),
      [{ nama_guru: 'Guru 2', no_hp: null, w: null, a: 'bahasa', b: null, uid: null }]);
  });
  await uji('cadangan lengkap, lalu data yang hilang dipulihkan tanpa menimpa', async () => {
    const urutan = ['users', 'kelas', 'mata_pelajaran', 'guru', 'siswa', 'jadwal', 'sesi_absensi', 'absensi', 'koreksi_absensi', 'pengaturan_gerbang', 'absensi_harian', 'hari_libur'];
    for (const t of [guru, siswa, kepsek]) await panggil('cadanganData', t, { tabel: 'siswa' }, 'permission-denied');
    for (const tabel of [undefined, 'sesi_rahasia', 'x"; drop table siswa']) await panggil('cadanganData', admin, { tabel }, 'invalid-argument');
    const awal = Date.now();
    const potongan = []; const jumlah = {};
    for (const tabel of [...urutan].reverse()) {
      let setelah = null; jumlah[tabel] = 0;
      do {
        const h = await panggil('cadanganData', admin, { tabel, setelah });
        if (h.rows.length) potongan.push(gzipSync(JSON.stringify({ tabel, rows: h.rows }) + '\n'));
        jumlah[tabel] += h.rows.length; setelah = h.next;
      } while (setelah !== null);
      const skema = tabel === 'koreksi_absensi' ? 'private' : 'public';
      assert.equal(jumlah[tabel], Number((await sql(`select count(*) n from ${skema}.${tabel}`))[0].n), tabel);
    }
    assert.ok(jumlah.absensi > 150000 && jumlah.koreksi_absensi > 0 && jumlah.absensi_harian > 0);
    potongan.push(gzipSync(JSON.stringify({ selesai: true, jumlah }) + '\n'));
    const berkas = Buffer.concat(potongan);
    console.log(`        cadangan ${Date.now() - awal} ms, ${Math.round(berkas.length / 1024)} KB`);

    const map = mkdtempSync(join(tmpdir(), 'sia-'));
    const skrip = (isi, ...arg) => new Promise((selesai) => {
      writeFileSync(join(map, 'c.jsonl.gz'), isi);
      const p = spawn(process.execPath, [fileURLToPath(new URL('../../scripts/pulihkan-cadangan.mjs', import.meta.url)), join(map, 'c.jsonl.gz'), ...arg],
        { env: { ...process.env, SUPABASE_URL: s.url, SUPABASE_SECRET_KEY: 'sb_secret_demo' } });
      let teks = ''; p.stdout.on('data', (d) => { teks += d; }); p.stderr.on('data', (d) => { teks += d; });
      p.on('close', (kode) => selesai({ kode, teks }));
    });
    try {
      const sidik = async () => (await sql(`select md5(string_agg(x::text, '|' order by x::text)) m from (
        select to_jsonb(a) x from absensi a union all select to_jsonb(k) from private.koreksi_absensi k union all select to_jsonb(h) from absensi_harian h
        union all select to_jsonb(l) from hari_libur l union all select to_jsonb(e) from sesi_absensi e union all select to_jsonb(j) from jadwal j union all select to_jsonb(w) from siswa w) z`))[0].m;
      const semula = await sidik();
      const alamatUji = (await sql("select alamat from siswa where id = 'uji'"))[0].alamat;
      // Berkas yang terpotong ditolak sebelum menyentuh server.
      assert.equal((await skrip(Buffer.concat(potongan.slice(0, -1)))).kode, 1);
      await sql('delete from absensi'); await sql('delete from absensi_harian'); await sql('delete from hari_libur');
      await sql('update sesi_absensi set id_jadwal = null'); await sql('delete from sesi_absensi'); await sql('delete from jadwal');
      await sql("delete from siswa where id like 'besar-%'");
      await sql("update siswa set alamat = 'Alamat baru' where id = 'uji'");
      const cek = await skrip(berkas);
      assert.equal(cek.kode, 0, cek.teks);
      assert.match(cek.teks, /belum ada yang diubah/i);
      assert.equal(Number((await sql('select count(*) n from absensi'))[0].n), 0);
      const pulih = await skrip(berkas, '--jalankan');
      assert.equal(pulih.kode, 0, pulih.teks);
      assert.equal((await sql("select alamat from siswa where id = 'uji'"))[0].alamat, 'Alamat baru');
      await sql(`update siswa set alamat = $1 where id = 'uji'`, [alamatUji]);
      assert.equal(await sidik(), semula);
      // Id riwayat koreksi berikutnya tidak bentrok dengan yang dipulihkan.
      await sql("insert into private.koreksi_absensi(id_absensi, nama, dari, ke, alasan) select id, 'x', 'alpa', 'izin', 'x' from absensi limit 1");
      // Siswa yang tidak bisa dipulihkan tidak menggagalkan sisanya.
      const yatim = await fetch(s.url + '/rest/v1/rpc/pulihkanCadangan', { method: 'POST', headers: { apikey: 'sb_secret_demo', 'Content-Type': 'application/json' },
        body: JSON.stringify({ data: { tabel: 'siswa', rows: ['uji', 'tidak-ada'].map((k, i) => ({ id: 'yatim' + i, uid: crypto.randomUUID(), nisn: '900000000' + i, nama_siswa: 'Y', jenis_kelamin: 'L', id_kelas: k })) } }) });
      assert.deepEqual(await yatim.json(), { hilang: 2, pulih: 1 });
      assert.deepEqual(await sql("select uid, status_siswa from siswa where id = 'yatim0'"), [{ uid: null, status_siswa: 'aktif' }]);
    } finally { rmSync(map, { recursive: true, force: true }); }
  });
  console.log('Semua tes backend lulus.');
} finally {
  await s.matikan();
}
