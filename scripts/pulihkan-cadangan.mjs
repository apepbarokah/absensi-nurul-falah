// Memulihkan baris yang hilang dari berkas cadangan aplikasi. Data yang masih ada tidak ditimpa.
// Tanpa --jalankan, skrip hanya menghitung apa yang hilang.
import { readFileSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';

const urutan = ['kelas', 'mata_pelajaran', 'guru', 'siswa', 'jadwal', 'sesi_absensi', 'absensi', 'koreksi_absensi', 'absensi_harian', 'hari_libur'];
const [berkas, ...opsi] = process.argv.slice(2);
const jalankan = opsi.includes('--jalankan');
const berhenti = (pesan) => { console.error(pesan); process.exit(1); };

if (!berkas) berhenti('Cara pakai: node scripts/pulihkan-cadangan.mjs <berkas cadangan> [--jalankan]');
const kunci = process.env.SUPABASE_SECRET_KEY;
if (!kunci) berhenti('Isi SUPABASE_SECRET_KEY dulu dengan kunci sb_secret_... dari dasbor Supabase.');
const url = process.env.SUPABASE_URL ?? JSON.parse(readFileSync(new URL('../config/supabase.json', import.meta.url), 'utf8')).SUPABASE_URL;

let baris;
try {
  // Dibaca per baris karena seluruh isi bisa melebihi batas panjang teks.
  const isi = gunzipSync(readFileSync(berkas));
  baris = [];
  for (let awal = 0, akhir; (akhir = isi.indexOf(10, awal)) >= 0; awal = akhir + 1) baris.push(JSON.parse(isi.toString('utf8', awal, akhir)));
} catch (salah) { berhenti('Berkas cadangan tidak dapat dibaca: ' + salah.message); }
const penutup = baris.pop();
const jumlah = {};
for (const b of baris) jumlah[b.tabel] = (jumlah[b.tabel] ?? 0) + b.rows.length;
if (!penutup?.selesai || Object.entries(penutup.jumlah).some(([tabel, n]) => (jumlah[tabel] ?? 0) !== n)) {
  berhenti('Berkas cadangan tidak lengkap. Gunakan berkas lain.');
}

async function kirim(data) {
  const r = await fetch(url + '/rest/v1/rpc/pulihkanCadangan', { method: 'POST',
    headers: { apikey: kunci, 'Content-Type': 'application/json' }, body: JSON.stringify({ data }) });
  const hasil = await r.json();
  if (!r.ok) berhenti(`Gagal pada ${data.tabel}: ${hasil.message}. Aman dijalankan ulang.`);
  return hasil;
}
console.log('Server: ' + url);
for (const tabel of urutan) {
  let hilang = 0; let pulih = 0;
  for (const { rows } of baris.filter((b) => b.tabel === tabel)) {
    for (let i = 0; i < rows.length; i += 1000) {
      const h = await kirim({ tabel, rows: rows.slice(i, i + 1000), uji: !jalankan });
      hilang += h.hilang; pulih += h.pulih;
    }
  }
  console.log(`${tabel}: ${jumlah[tabel] ?? 0} di cadangan, ${hilang} hilang` + (jalankan ? `, ${pulih} dipulihkan` : ''));
}
console.log(jalankan ? 'Selesai. Buat ulang akun yang hilang dari aplikasi.' : 'Belum ada yang diubah. Tambahkan --jalankan untuk memulihkan.');
