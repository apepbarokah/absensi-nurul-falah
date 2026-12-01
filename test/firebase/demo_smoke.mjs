import assert from 'node:assert/strict';

const project = 'demo-absensi-u1';
const port = Number(process.env.DEMO_PORT_OFFSET ?? 0);
const authBase = 'http://127.0.0.1:' + (9099+port) + '/identitytoolkit.googleapis.com/v1';
const functionsBase = 'http://127.0.0.1:' + (5001+port) + '/' + project + '/us-central1/';
const firestoreBase = 'http://127.0.0.1:' + (8080+port) + '/v1/projects/' + project + '/databases/(default)/documents/';
const suffix = Date.now().toString(36);
const headers = (token) => ({
  'Content-Type': 'application/json',
  ...(token ? { Authorization: 'Bearer ' + token } : {}),
});
async function request(url, method, payload, token) {
  const response = await fetch(url, { method, headers: headers(token),
    body: payload ? JSON.stringify(payload) : undefined });
  return { ok: response.ok, status: response.status, value: await response.json() };
}
async function login(username, password = 'ujiSandi123', expected = true) {
  const response = await request(authBase + '/accounts:signInWithPassword?key=fake-key', 'POST',
    { email: username + '@absensi.local', password, returnSecureToken: true });
  assert.equal(response.ok, expected, JSON.stringify(response.value.error ?? {}));
  return response.value.idToken;
}
async function call(name, token, data = {}, expectedStatus) {
  const response = await request(functionsBase + name, 'POST', { data }, token);
  if (expectedStatus) {
    assert.equal(response.value.error?.status, expectedStatus, name + ' ' + JSON.stringify(response.value));
    return response.value.error;
  }
  assert.equal(response.ok, true, name + ' ' + JSON.stringify(response.value));
  return response.value.result;
}
async function write(path, fields) {
  const response = await request(firestoreBase + path, 'PATCH', { fields }, 'owner');
  assert.equal(response.ok, true, JSON.stringify(response.value));
}
const stamp = (ms) => ({ timestampValue: new Date(ms).toISOString() });

const [admin, teacher, student, otherStudent, principal, inactive] = await Promise.all(
  ['admin', 'guru', 'siswa', 'siswa3', 'kepsek', 'nonaktif'].map((name) => login(name)),
);
await call('berandaData', inactive, {}, 'PERMISSION_DENIED');
await call('dataMaster', principal, { jenis: 'siswa' }, 'PERMISSION_DENIED');
assert.equal((await call('dataMaster', admin, { jenis: 'siswa', cari: '1234567890' })).rows[0].id, 'uji');
await call('hapusMaster', admin, { jenis: 'kelas', id: 'uji' }, 'FAILED_PRECONDITION');
await call('imporSiswa', teacher, {rows:[]}, 'PERMISSION_DENIED');
const imported = { nisn: String(Date.now()).slice(-10), nama_siswa:'Siswa Excel',
  id_kelas:'xi-b', jenis_kelamin:'P' };
assert.equal((await call('imporSiswa', admin, {rows:[imported]})).jumlah, 1);
await call('imporSiswa', admin, {rows:[imported]}, 'ALREADY_EXISTS');
const slot = await call('jadwalSaya', teacher);
const today = slot.rows.find((row) => Number(row.hari) === slot.hari);
assert.ok(today, 'Jalankan uji sesi pada Senin–Sabtu.');
await call('simpanMaster', admin, {
  jenis: 'jadwal', nilai: { ...today, hari: String(today.hari) },
}, 'ALREADY_EXISTS');

const classroom = await call('simpanMaster', admin, {
  jenis: 'kelas', nilai: { nama_kelas: 'Kelas uji ' + suffix, jurusan: 'IPA', tingkat: 'XI' },
});
await call('simpanMaster', admin, { jenis: 'kelas', id: classroom.id,
  nilai: { nama_kelas: 'Kelas diubah ' + suffix, jurusan: 'IPS', tingkat: 'XI' } });
assert.equal((await call('dataMaster', admin, { jenis: 'kelas', cari: 'diubah ' + suffix })).rows.length, 1);
await call('hapusMaster', admin, { jenis: 'kelas', id: classroom.id });
const username = 'uji.' + suffix;
const account = await call('buatAkun', admin, { nama: 'Calon kepsek ' + suffix, username, role: 'kepala_sekolah', password: 'awalSandi123' });
await login(username, 'awalSandi123');
const reset = await call('kelolaAkun', admin, { id: account.uid, aksi: 'reset' });
await login(username, reset.password);
await call('kelolaAkun', admin, { id: account.uid, aksi: 'nonaktif' });
await login(username, reset.password, false);
await call('kelolaAkun', admin, { id: account.uid, aksi: 'aktif' });
await login(username, reset.password);

const created = await call('buatSesi', teacher, { id_jadwal: today.id, durasi: 10, batas: 5 });
const qr = { id_sesi: created.id_sesi, token: created.token };
const initialClose = (await call('daftarHadir', teacher, qr)).session.jam_ditutup;
assert.equal((await call('tambahWaktuSesi', teacher, qr)).jam_ditutup, initialClose + 300000);
await write('sesi_absensi/' + qr.id_sesi + '/rahasia/token', {
  token: {stringValue:qr.token}, rotated:{integerValue:String(Date.now()-10010)},
});
const refreshed = await call('tokenSesi', teacher, qr);
assert.notEqual(refreshed.token, qr.token);
assert.equal(refreshed.refreshAfterMs, 10000);
qr.token = refreshed.token;
await call('validasiQr', otherStudent, qr, 'PERMISSION_DENIED');
await call('validasiQr', student, { ...qr, token: 'QR-salah' }, 'INVALID_ARGUMENT');
const secret = await request(firestoreBase + 'sesi_absensi/' + qr.id_sesi + '/rahasia/token', 'GET', null, student);
assert.equal(secret.status, 403);
const snapshot = await call('validasiQr', student, qr);
assert.equal(snapshot.status, 'hadir');
assert.equal(snapshot.mapel, 'Matematika');
assert.ok(!(await call('daftarHadir', teacher, qr)).rows.some((row) => row.status_absensi));
const direct = await request(firestoreBase + 'absensi/penulisan-uji', 'PATCH', { fields: {} }, student);
assert.equal(direct.status, 403);
assert.ok(snapshot.bukti_pindai);
await write('sesi_absensi/' + qr.id_sesi + '/rahasia/token', {
  token: {stringValue: qr.token}, rotated: {integerValue: String(Date.now()-12010)},
});
await call('validasiQr', student, qr, 'INVALID_ARGUMENT');
const proof = {id_sesi: qr.id_sesi, bukti_pindai: snapshot.bukti_pindai};
await call('konfirmasiAbsensi', otherStudent, proof, 'INVALID_ARGUMENT');
const confirmation = await call('konfirmasiAbsensi', student, proof);
assert.equal(confirmation.status, 'hadir');
await call('konfirmasiAbsensi', student, proof, 'ALREADY_EXISTS');
const attachment = Buffer.from('%PDF-1.4\n%%EOF').toString('base64');
await call('inputIzinSakit', teacher, { id_sesi: qr.id_sesi, id_siswa: 'nara', status: 'izin',
  keterangan: 'Izin dummy', lampiran:{name:'izin.pdf',bytes:attachment} });
const attachmentData = await call('bukaLampiran', teacher, {id:qr.id_sesi+'_nara'});
assert.equal(attachmentData.bytes, attachment);
await call('bukaLampiran', otherStudent, {id:qr.id_sesi+'_nara'}, 'PERMISSION_DENIED');
assert.equal((await call('tutupSesi', teacher, qr)).alpa, 1);
const detail = await call('daftarHadir', teacher, qr);
assert.equal(detail.session.status_sesi, 'ditutup');
assert.deepEqual(detail.rows.map((row) => row.status_absensi).sort(), ['alpa', 'hadir', 'izin']);
assert.ok(detail.rows.every((row) => row.dikunci));
await call('inputIzinSakit', teacher, { id_sesi: qr.id_sesi, id_siswa: 'nara', status: 'sakit', keterangan: 'Uji' }, 'FAILED_PRECONDITION');
const myReport = await call('rekapAbsensi', student);
assert.ok(myReport.rows.length > 0 && myReport.rows.every((row) => row.id_siswa === 'uji'));
const teacherReport = await call('rekapAbsensi', teacher);
assert.ok(teacherReport.rows.length > 0 && teacherReport.rows.every((row) => row.id_kelas === 'uji'));
const principalReport = await call('rekapAbsensi', principal);
assert.deepEqual([...new Set(principalReport.rows.map((row) => row.id_kelas))].sort(), ['uji', 'xi-b']);
assert.equal((await call('filterRekap', teacher)).mapel.length, 1);

const now = Date.now();
const ghost = 'uji-kedaluwarsa-' + suffix;
const historical = {
  id_jadwal: { stringValue: today.id }, id_kelas: { stringValue: 'uji' },
  id_guru: { stringValue: 'uji' }, uid_guru: { stringValue: detail.session.uid_guru },
  id_mapel: { stringValue: 'matematika' }, status_sesi: { stringValue: 'aktif' },
  tanggal: stamp(Date.parse(slot.tanggal + 'T00:00:00+07:00')),
  jam_dibuka: stamp(now - 720000), jam_ditutup: stamp(now - 60000), batas_tepat_waktu: stamp(now - 360000),
};
const ghostToken = 'token-dummy-' + suffix;
await write('sesi_absensi/' + ghost, historical);
await write('sesi_absensi/' + ghost + '/rahasia/token', { token: { stringValue: ghostToken } });
await call('validasiQr', student, { id_sesi: ghost, token: ghostToken }, 'DEADLINE_EXCEEDED');
await call('sesiSaya', teacher);
const lateClose = await call('daftarHadir', teacher, { id_sesi: ghost });
assert.equal(lateClose.session.status_sesi, 'ditutup');
assert.ok(lateClose.rows.every((row) => row.status_absensi === 'alpa' && row.dikunci));
const tardy = 'uji-terlambat-' + suffix;
await write('sesi_absensi/' + tardy, { ...historical, jam_ditutup: stamp(now + 300000) });
await write('sesi_absensi/' + tardy + '/rahasia/token', { token: { stringValue: ghostToken } });
const lateQr = { id_sesi: tardy, token: ghostToken };
assert.equal((await call('validasiQr', student, lateQr)).status, 'terlambat');
const concurrent = await Promise.all([1, 2].map(() =>
  request(functionsBase + 'konfirmasiAbsensi', 'POST', { data: lateQr }, student)));
assert.equal(concurrent.filter((response) => response.ok).length, 1);
assert.ok(concurrent.some((response) => response.value.result?.status === 'terlambat'));
assert.ok(concurrent.some((response) => response.value.error?.status === 'ALREADY_EXISTS'));
await call('tutupSesi', teacher, lateQr);
const manualSlot = 'uji-manual-' + suffix;
await write('jadwal/' + manualSlot, {
  id_kelas: {stringValue: today.id_kelas},
  id_guru: {stringValue: today.id_guru},
  id_mapel: {stringValue: today.id_mapel},
  hari: {stringValue: String(today.hari)},
  jam_mulai: {stringValue: today.jam_mulai},
  jam_selesai: {stringValue: today.jam_selesai},
});
const manual = await call('buatSesi', teacher, {id_jadwal: manualSlot, mode:'manual'});
assert.equal(manual.token, null);
const manualData = {id_sesi: manual.id_sesi};
await call('tokenSesi', teacher, manualData, 'FAILED_PRECONDITION');
assert.ok(!(await call('sesiSaya', student)).rows.some(row => row.id === manual.id_sesi));
await call('simpanAbsensiManual', student, {...manualData,id_siswa:'uji',status:'hadir'}, 'PERMISSION_DENIED');
await call('simpanAbsensiManual', teacher, {...manualData,id_siswa:'sari',status:'alpa'}, 'NOT_FOUND');
await call('simpanAbsensiManual', teacher, {...manualData,id_siswa:'uji',status:'hadir'});
await call('simpanAbsensiManual', teacher, {...manualData,id_siswa:'uji',status:'izin'}, 'INVALID_ARGUMENT');
await call('simpanAbsensiManual', teacher, {...manualData,id_siswa:'uji',status:'izin',keterangan:'Izin dikonfirmasi'});
await call('simpanAbsensiManual', teacher, {...manualData,id_siswa:'nara',status:'sakit',keterangan:'Sakit dikonfirmasi'});
await call('simpanAbsensiManual', teacher, {...manualData,id_siswa:'rana',status:'alpa'});
assert.equal((await call('tutupSesi', teacher, manualData)).alpa, 0);
assert.deepEqual((await call('daftarHadir', teacher, manualData)).rows.map(row=>row.status_absensi).sort(), ['alpa','izin','sakit']);
await call('simpanAbsensiManual', teacher, {...manualData,id_siswa:'rana',status:'hadir'}, 'FAILED_PRECONDITION');
console.log('Lulus: CRUD, bentrok, akun, Firebase Rules, QR, transaksi, Izin/Sakit, Alpa, kedaluwarsa, hak akses rekap, dan absensi manual.');
