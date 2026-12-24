# Panduan memasang Supabase

Ikuti sekali saja, berurutan. Nama menu di dasbor Supabase dapat sedikit berubah.

## 1. Buat proyek

1. Buka <https://supabase.com>, lalu masuk atau daftar.
2. Pilih **New project** dengan paket **Free** dan region **Southeast Asia (Singapore)**.
3. Buat kata sandi database dan simpan di tempat aman. Aplikasi tidak memakainya.

## 2. Pasang database

1. Buka **SQL Editor > New query**.
2. Salin seluruh isi `supabase/SETUP_SUPABASE.sql`, tempel, lalu tekan **Run**.

Berkas ini aman dijalankan ulang. Data yang sudah ada tidak dihapus.

## 3. Tutup pendaftaran umum

Buka **Authentication > Sign In / Providers**, lalu matikan **Allow new users to sign up**. Biarkan penyedia **Email** tetap aktif. Akun hanya dibuat oleh admin dari dalam aplikasi.

## 4. Pasang fungsi akun

1. Buka **Edge Functions > Deploy a new function > Via Editor**.
2. Beri nama persis `kelola-akun`.
3. Ganti seluruh isi editor dengan isi `supabase/functions/kelola-akun/index.ts`, lalu **Deploy**.
4. Di pengaturan fungsi itu, matikan **Verify JWT**. Fungsi ini memeriksa sendiri bahwa pemanggilnya admin yang aktif.

Kunci rahasia tersedia otomatis untuk fungsi ini dan tidak perlu disalin ke mana pun.

## 5. Buat admin pertama

1. Buka **Authentication > Users > Add user > Create new user**.
2. Isi email `admin@absensi.local`, buat kata sandi kuat, dan centang **Auto Confirm User**.
3. Di **SQL Editor**, jalankan perintah berikut. Ganti namanya.

```sql
select private.jadikan_admin('admin@absensi.local', 'Nama Admin');
```

Di aplikasi, admin masuk dengan username `admin`. Jika Supabase menolak alamat `.local`, pakai email asli lalu masuk dengan email lengkap, dan laporkan karena pembuatan akun dari aplikasi memakai akhiran yang sama.

## 6. Sambungkan aplikasi

1. Salin `config/supabase.contoh.json` menjadi `config/supabase.json`.
2. Isi dengan **Project URL** dan **Publishable key** dari **Project Settings > API Keys**.

Jangan pernah memakai kunci **secret** atau **service_role** di berkas ini. Publishable key boleh berada di dalam aplikasi karena semua tabel tertutup.

## 7. Coba, lalu buat APK

```powershell
flutter run -d chrome --dart-define-from-file=config/supabase.json
```

```powershell
flutter build apk --release --target-platform android-arm64 --dart-define-from-file=config/supabase.json
```

```powershell
flutter build web --release --dart-define-from-file=config/supabase.json
```

Urutan mengisi data: mata pelajaran, kelas, guru (bisa impor Excel), siswa (bisa impor Excel), jadwal (bisa impor Excel), lalu akun.

Sebelum dipakai seluruh sekolah, uji dulu satu kelas: buat akun dari aplikasi, buka QR, pindai dari dua HP, unggah satu lampiran, dan tutup sesi.

## Batas paket gratis

- Proyek dijeda setelah sekitar satu minggu tanpa pemakaian, misalnya saat libur. Datanya tetap ada. Aktifkan lagi lewat **Restore project** di dasbor.
- Tidak ada cadangan otomatis. Unduh cadangan dari aplikasi secara berkala (lihat di bawah).
- Periksa kuota terbaru di <https://supabase.com/pricing>.

## Cadangan data

Admin membuka **Data Master > Unduh cadangan data**, misalnya setiap Jumat dan sebelum naik kelas atau mengosongkan jadwal. Simpan berkasnya di tempat aman di luar HP, karena isinya data pribadi siswa.

Yang tidak ikut: kata sandi, berkas lampiran izin/sakit, notifikasi, dan token QR.

Pemulihan memerlukan Node.js dan kunci rahasia (**Project Settings > API Keys > Secret keys**). Jangan simpan kunci itu di dalam proyek. Langkah pertama hanya menghitung data yang hilang:

```powershell
$env:SUPABASE_SECRET_KEY = Read-Host "Kunci rahasia"
```

```powershell
node scripts/pulihkan-cadangan.mjs "C:\lokasi\cadangan-sia-2026-12-25.jsonl.gz"
```

Jika hasilnya sesuai, jalankan perintah yang sama dengan tambahan `--jalankan`. Setelah selesai, tutup jendela PowerShell agar kuncinya ikut hilang.

Pemulihan hanya mengisi baris yang hilang. Data yang masih ada tetapi telanjur diubah tidak dikembalikan. Akun login yang hilang dibuat ulang dari aplikasi, dan jam gerbang diatur ulang bila memakai proyek baru.
