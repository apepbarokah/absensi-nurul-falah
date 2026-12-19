// Mengisi data contoh lewat API Supabase. Jangan jalankan pada database sekolah.
import { fileURLToPath } from 'node:url';
import { demoSubjectFor, demoSubjects } from '../firebase/demo_subjects.mjs';

const nama = ['Alya Putri','Bagas Pratama','Citra Maharani','Dimas Saputra','Elsa Nabila','Fajar Ramadhan','Gita Ananda','Hana Safitri',
  'Iqbal Prasetyo','Jihan Aulia','Kirana Dewi','Lukman Hakim','Maya Lestari','Naufal Rizky','Nisa Rahma','Oki Hartanto','Putri Amelia',
  'Qori Azizah','Raka Aditya','Rania Zahra','Salsa Azzahra','Tegar Maulana','Umi Hanifah','Vina Andini','Wahyu Hidayat','Yasmin Karina',
  'Zaki Nugraha','Zalfa Aisyah'];
const kelas = [['uji','XI IPA','IPA','XI'],['xi-b','XI IPS','IPS','XI'],['x-ipa','X IPA','IPA','X'],['x-ips','X IPS','IPS','X'],
  ['xii-ipa','XII IPA','IPA','XII'],['xii-ips','XII IPS','IPS','XII']];
const guru = [['uji','Bu Rani',['matematika','fisika']],['guru-b','Pak Hendra',['bahasa','bahasa-inggris']],
  ['calon','Bu Maya',['bahasa-arab','al-quran-hadis']],['demo-guru-4','Pak Yusuf',['kimia','biologi']],
  ['demo-guru-5','Bu Ratna',['ekonomi','sosiologi']],['demo-guru-6','Pak Nabil',['geografi','pancasila']],
  ['demo-guru-7','Bu Farah',['akidah-akhlak']],['demo-guru-8','Pak Ilham',['fikih']]];
export const sandiDemo = 'ujiSandi123';

export async function isiData(url, kunci) {
  async function kirim(jalur, isi) {
    const r = await fetch(url + jalur, { method: 'POST', body: JSON.stringify(isi), headers: { apikey: kunci, Authorization: 'Bearer ' + kunci,
      'Content-Type': 'application/json', Prefer: 'resolution=merge-duplicates,return=minimal' } });
    const teks = await r.text();
    if (!r.ok) throw new Error(jalur + ': ' + r.status + ' ' + teks);
    return teks ? JSON.parse(teks) : null;
  }
  const tabel = (t, baris) => kirim('/rest/v1/' + t, baris);
  const uid = {};
  const akun = [['admin','Pak Arif','admin'],['guru','Bu Rani','guru'],['guru2','Pak Hendra','guru'],['siswa',nama[1],'siswa'],
    ['siswa2',nama[0],'siswa'],['siswa3',nama[5],'siswa'],['kepsek','Bu Dewi','kepala_sekolah'],['nonaktif','Nonaktif','siswa']];
  for (const [username] of akun) {
    uid[username] = (await kirim('/auth/v1/admin/users', { email: username + '@absensi.local', password: sandiDemo, email_confirm: true })).id;
  }
  await tabel('users', akun.map(([username, n, role]) => ({ uid: uid[username], username, nama: n, role, status: username === 'nonaktif' ? 'nonaktif' : 'aktif' })));
  await tabel('kelas', kelas.map(([id, nama_kelas, jurusan, tingkat]) => ({ id, nama_kelas, jurusan, tingkat })));
  await tabel('mata_pelajaran', Object.entries(demoSubjects).map(([id, nama_mapel]) => ({ id, nama_mapel })));
  const idKhusus = { 0: 'nara', 1: 'uji', 2: 'rana', 5: 'sari' };
  const nisn = { uji: '1234567890', nara: '9000000002', sari: '9000000003', rana: '9000000004' };
  const siswa = nama.map((nama_siswa, i) => {
    const id = idKhusus[i] ?? 'demo-siswa-' + (i + 1);
    return { id, uid: uid[{ 0: 'siswa2', 1: 'siswa', 5: 'siswa3' }[i]] ?? null, nisn: nisn[id] ?? String(9100000001 + i), nis: 'D' + String(i + 1).padStart(3, '0'),
      nama_siswa, jenis_kelamin: i % 2 ? 'P' : 'L', alamat: 'Alamat contoh ' + (i + 1), id_kelas: kelas[Math.floor(i * kelas.length / nama.length)][0],
      nama_ortu: 'Wali contoh ' + (i + 1), no_hp_ortu: '0000000000' };
  });
  await tabel('siswa', siswa);
  await tabel('guru', guru.map(([id, nama_guru, m], i) => ({ id, uid: uid[{ uji: 'guru', 'guru-b': 'guru2' }[id]] ?? null, nip: String(9876543210 + i),
    nama_guru, no_hp: '0000000000', wali_kelas_id_kelas: id === 'uji' ? 'uji' : null, id_mapel_1: m[0], id_mapel_2: m[1] ?? null })));
  const pengajar = Object.fromEntries(guru.flatMap(([id, , m]) => m.map((x) => [x, id])));
  const jadwal = [];
  for (let hari = 1; hari <= 6; hari++) {
    kelas.forEach(([id_kelas], i) => {
      const id_mapel = demoSubjectFor(i, hari);
      jadwal.push({ id: 'abcdef'[i] + hari, id_kelas, id_guru: pengajar[id_mapel], id_mapel, hari,
        jam_mulai: String(6 + i).padStart(2, '0') + ':00', jam_selesai: String(7 + i).padStart(2, '0') + ':00' });
    });
  }
  await tabel('jadwal', jadwal);
  const status = ['hadir','terlambat','izin','sakit','alpa']; const sesi = []; const absensi = [];
  for (let mundur = 0; mundur < 12; mundur++) {
    const tanggal = new Date(Date.now() + 7 * 3600000 - mundur * 86400000).toISOString().slice(0, 10);
    const jam = (menit) => new Date(Date.parse(tanggal + 'T00:00:00+07:00') + (300 + menit) * 60000).toISOString();
    kelas.forEach(([id_kelas], i) => {
      const id = 'contoh-' + 'abcdef'[i] + '-' + tanggal;
      sesi.push({ id, id_kelas, id_guru: i ? 'guru-b' : 'uji', id_mapel: i ? 'bahasa' : 'matematika', tanggal, jam_dibuka: jam(0),
        batas_tepat_waktu: jam(5), jam_ditutup: jam(10), status_sesi: 'ditutup' });
      siswa.filter((s) => s.id_kelas === id_kelas).forEach((s, n) => {
        const st = mundur === 0 ? (n === 2 ? 'izin' : 'hadir') : status[(mundur + n * 2 + (i ? 3 : 0)) % 5];
        absensi.push({ id: id + '_' + s.id, id_sesi: id, id_siswa: s.id, status_absensi: st, jam_absen: jam(1), dicatat_oleh: 'sistem',
          keterangan: ['izin', 'sakit'].includes(st) ? 'Keterangan contoh' : '', dikunci: true });
      });
    });
  }
  await tabel('sesi_absensi', sesi);
  await tabel('absensi', absensi);
  await tabel('notifikasi', [['admin','Notifikasi pertama'],['admin','Notifikasi kedua'],['guru','Notifikasi privat guru']].map(([u, judul], i) => ({
    id: '00000000-0000-4000-8000-00000000000' + (i + 1), uid_penerima: uid[u], judul, isi: 'Data contoh', waktu: new Date(Date.now() - (3 - i) * 60000).toISOString() })));
  console.log('Data contoh siap: 28 siswa, 8 guru, 6 kelas.');
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const { SUPABASE_URL: url, SUPABASE_SERVICE_ROLE_KEY: kunci } = process.env;
  if (!url || !kunci || !process.argv.includes('--proyek-demo')) {
    console.error('Isi SUPABASE_URL dan SUPABASE_SERVICE_ROLE_KEY proyek DEMO, lalu tambahkan --proyek-demo. Jangan pakai proyek sekolah.');
    process.exit(1);
  }
  await isiData(url.replace(/\/+$/, ''), kunci);
}
