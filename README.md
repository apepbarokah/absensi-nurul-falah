# Sistem Absensi QR MA Nurul Falah

Aplikasi Flutter dengan Supabase (Auth, PostgreSQL, Storage, dan satu Edge Function). Untuk memasang server sekolah, ikuti [docs/PANDUAN_SUPABASE.md](docs/PANDUAN_SUPABASE.md).

## Jalankan demo

Siapkan Flutter dan Node.js 22 atau yang lebih baru. Demo tidak memerlukan akun Supabase.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ./scripts/demo-supabase.ps1 -Target Web
```

Ganti `Web` dengan `Emulator` atau `Phone` (HP lewat USB). Di VS Code, pilih konfigurasi **Absensi Demo** lalu tekan **F5**. Data demo disimpan di `.supabase-demo`. Untuk mengulang dari awal, hentikan server demo lalu hapus folder itu.

| Username | Peran |
| --- | --- |
| `admin` | Admin |
| `guru`, `guru2` | Guru di dua kelas berbeda |
| `siswa`, `siswa2` | Siswa kelas XI IPA |
| `siswa3` | Siswa kelas XI B |
| `kepsek` | Kepala Sekolah |
| `nonaktif` | Siswa untuk uji penolakan akses |

Kata sandi semua akun demo adalah `ujiSandi123`. Jadwal demo berlaku Senin–Sabtu, 06.00–12.00 WIB. Di luar jam itu, admin dapat menambah jadwal baru. Pilih **Salin kode demo** di layar sesi guru, lalu tempel di **Pindai QR** pada sesi siswa di jendela penyamaran.

## Verifikasi

```powershell
npm.cmd test --prefix test/supabase
flutter analyze
flutter test test
```

Dengan server demo menyala, jalankan juga tes integrasi satu per satu.

```powershell
flutter test integration_test/u1_flow_test.dart -d windows
flutter test integration_test/lampiran_test.dart -d windows
```

## Susunan backend

- `supabase/SETUP_SUPABASE.sql`: tabel, aturan akses, dan semua fungsi.
- `supabase/functions/kelola-akun`: membuat, mereset, dan menonaktifkan akun.
- `test/supabase`: server demo, data contoh, dan tes backend.

Versi Firebase lama tetap ada di cabang `main`. Folder `functions`, `test/firebase`, dan `scripts/run-demo.ps1` masih dipakai tugas Windows demo lama dan tidak dipakai aplikasi ini.
