# Audit UI/UX Fase U0 — MA Nurul Falah

Audit ini membandingkan seluruh layar dan jalur navigasi dalam `lib/` dengan `prd-ui-ux-per-role.md` (§2–8, §10–12), serta dependensi lokalnya dengan `prd-firebase.md` (§5–12, §17). Untuk tampilan, PRD UI/UX §2.1 menggunakan putih dan biru serta menggantikan identitas hijau pada PRD Firebase §13. Perintah Fase 0 di PRD Firebase berada di luar lingkup audit U0.

## Layar yang tersedia dan celah per peran

| Layar atau modul | Tersedia di kode | Celah terhadap PRD UI/UX |
|---|---|---|
| Login dan pemuatan sesi (§3.1) | `LoginScreen`, form email/kata sandi, validasi, indikator proses, dan Firebase Auth. Form bisa digulir dan tidak menyediakan pendaftaran mandiri atau login Google. `MyApp` menentukan beranda berdasarkan role akun. | Label `Username / Email` tetapi input dikirim langsung sebagai email, tanpa pemetaan username. Satu kolom di semua ukuran, tanpa tombol lihat/sembunyikan sandi atau teks bantuan lupa sandi. Kesalahan autentikasi tampil lewat snackbar dan pesan sandi salah/pengguna tidak ditemukan dipisah. Penolakan atas status `users.status = nonaktif` tidak terlihat di kode klien. |
| Profil dan Notifikasi semua peran (§3.2–3.3) | `AuthService.signOut()` tersedia sebagai metode. | Belum ada layar profil, avatar dan data per peran, ganti sandi, tombol keluar dengan konfirmasi, daftar notifikasi, badge, atau aksi tandai dibaca. |
| Beranda Admin (§4.1) | `AdminDashboardScreen`, sapaan dan tombol contoh nonaktif. | Belum ada statistik siswa/guru/kelas, sesi aktif, persentase hari ini, grafik kelas, atau pintasan. Kartu Perlu perhatian masih berupa usulan PRD. |
| Data Master dan tindakan Admin (§4.2–4.4) | Belum ada layar atau rute. | Enam layar dan operasi belum tersedia: Siswa, Guru, Kelas, Mata Pelajaran, Jadwal, Akun. Termasuk pencarian NISN/nama, filter kelas, detail siswa, wali kelas, perlindungan penghapusan kelas berisi siswa, kisi mingguan, validasi bentrok, buat/reset/aktif/nonaktif akun dan salin sandi sementara. Dialog Izin/Sakit dengan keterangan untuk data belum dikunci juga belum ada. Impor Excel adalah usulan PRD. |
| Beranda Guru (§5.1) | `GuruDashboardScreen`, sapaan dan tombol Buat Sesi QR nonaktif. | Belum ada tanggal WIB, jadwal mengajar hari ini, status sesi dan sorotan jam berjalan, pintasan membuka/melanjutkan sesi, ringkasan terakhir, atau pintasan rekap kelas wali. |
| Alur sesi Guru (§5.2–5.4) | Belum ada layar atau rute. | Belum ada pengaturan jadwal, durasi, batas tepat waktu, QR aktif/proyeksi, hitung mundur, daftar hadir real time, Izin/Sakit, konfirmasi tutup, keadaan QR berakhir, atau ringkasan sesi beserta daftar Alpa. Penutupan otomatis dan notifikasinya bergantung pada backend. QR berputar, tambah waktu, dan paket wakelock tercatat sebagai usulan atau bergantung pada dukungan server. |
| Beranda Siswa (§6.1) | `SiswaDashboardScreen`, sapaan dan tombol Scan QR nonaktif. | Belum ada identitas kelas, kartu sesi aktif, jadwal hari ini, ringkasan bulan ini atau tiga aktivitas terakhir. |
| Scan, Jadwal, dan Riwayat Siswa (§6.2–6.5) | Belum ada layar atau rute. | Belum ada kamera/senter/bantuan izin, validasi, konfirmasi dan hasil; enam penolakan belum ditangani (kedaluwarsa, kelas lain, sudah absen, QR rusak, di luar jadwal, jaringan). Belum ada jadwal mingguan Senin–Sabtu, riwayat milik sendiri dengan filter bulan/status/mapel, ringkasan, atau detail guru dan keterangan. |
| Beranda Kepala Sekolah (§7) | `KepalaSekolahDashboardScreen`, sapaan dan tombol Rekap nonaktif. Beranda statis tidak memiliki aksi ubah/hapus. | Belum ada statistik harian/bulanan, Alpa hari ini, sesi berjalan, tren, perbandingan kelas, distribusi status, maupun kelompok kehadiran dengan filter kelas dan detail siswa. |
| Rekap Admin, Guru, Kepala Sekolah (§5.3, §7.2, §8) | Belum ada layar atau rute. | Belum ada periode harian/mingguan/bulanan/semester/tahun ajaran/kustom, pengelompokan Admin, filter kelas/mapel/status, tab per siswa/per sesi/statistik, sortir, detail sesi, persentase, kelompok kehadiran, PDF/Excel yang sesuai layar, dan pratinjau rapor siap cetak bertanda tangan. Batas akses semua kelas untuk Admin/Kepala Sekolah dan kelas ajar/wali untuk Guru perlu diverifikasi pada sumber data. |

## Rute, tema, dan komponen

- **Dua jalur setelah login.** `lib/main.dart:46–86` mendengarkan Firebase Auth, membaca role, lalu `main.dart:103–132` memilih widget `home`. `lib/login_screen.dart:39–67` juga memanggil `pushReplacementNamed` untuk `/admin`, `/guru`, `/siswa`, dan `/kepala`. Nama tersebut tidak didaftarkan di `MaterialApp`. Ini dapat menggagalkan pengalihan dari form walau autentikasi berhasil. Belum ada router terpusat, `go_router`, atau guard per rute.
- **Tema dan navigasi.** `lib/main.dart:95–101` dan seluruh beranda masih memakai hijau langsung di widget. Belum ada `ThemeData` bersama, sidebar pada ≥800 px, bar navigasi di bawah 800 px, batas konten 1200 px, submenu Data Master, atau lonceng notifikasi.
- **Komponen.** Yang dapat dipakai kembali ialah form login, widget Material dasar, dan `AuthService`. Komponen §2.3 belum tersedia sebagai komponen bersama: `StatusChip`, `StatCard`, `SectionHeader`, `EmptyState`, `ErrorState`, `SkeletonList`, `AppDataTable`, `FilterBar`, `ConfirmDialog`, `AppSnackbar`, `PersentaseBar`, `QrDisplay`, `AvatarInisial`. Spinner dan snackbar lokal baru menutup sebagian kebutuhan. Belum ada utilitas waktu WIB, daftar berpaginasi, atau pola keadaan loading/kosong/error/terisi. Ukuran sentuh, kontras, fokus keyboard, overflow 360 px dan keterbacaan QR proyektor belum terverifikasi.

## Dependensi Firebase yang memengaruhi fase UI

- **Auth dan profil.** `lib/auth_service.dart:41–59` membaca `users/{uid}.role` dari Firestore. Dokumen/role kosong dan kegagalan baca di `main.dart` dapat berakhir pada Beranda Siswa. PRD mengandalkan custom claim dan penolakan untuk akun nonaktif. Pemetaan akun email yang sudah ada perlu dipastikan sebelum mengubah kontrak login. Metode pendaftaran Firebase Auth ada di service dan tidak dipanggil oleh layar. Pembuatan akun melalui `buatAkun` belum terhubung.
- **Functions, Rules, konfigurasi dan tes lokal.** Workspace tidak berisi `functions/`, `firestore.rules`, `firestore.indexes.json`, `firebase.json`, suite Rules, atau konfigurasi CI yang ditemukan. `pubspec.yaml` sudah memuat Firebase Core, Auth, dan Firestore. Dependensi Functions, QR, grafik dan ekspor belum tercantum. Keberadaan atau perilaku layanan yang mungkin sudah terpasang di Firebase tidak bisa disimpulkan dari workspace ini.
- **Alur absensi dan akses data.** Satu-satunya akses Firestore yang ditemukan pada Dart adalah pembacaan `users/{uid}`. Belum ada integrasi lokal untuk `buatSesi`, `validasiQr`, `konfirmasiAbsensi`, `tutupSesi`, `inputIzinSakit`, penutupan otomatis, atau notifikasi. UI sesi dan rekap bergantung pada kontrak tersebut, Security Rules per peran, indeks kueri, serta data jadwal dan profil. Kunci sesi, Alpa otomatis, pencegahan catatan ganda, kerahasiaan token QR dan isolasi data lintas peran belum terverifikasi.

## Verifikasi baseline

- `flutter run --no-pub -d chrome` terhubung ke Chrome, lalu berhenti sebelum layar Login. Firebase Web melaporkan `FirebaseOptions cannot be null when creating the default app` saat `Firebase.initializeApp()` dipanggil di `lib/main.dart:19`. Temuan ini berlaku untuk peluncuran lokal yang diuji.
- `flutter analyze --no-pub` melaporkan 10 temuan pada SDK lokal (2 warning dan 8 info), termasuk dua nilai tak terpakai di layar Login. Syarat analisis bersih belum tercapai.
- `flutter test --no-pub` gagal pada satu-satunya tes bawaan. Tes masih mengharapkan widget penghitung dan memompa `MyApp` tanpa inisialisasi Firebase, sehingga muncul `[core/no-app]`.
- Tidak ada perangkat mobile aktif saat `flutter devices` diperiksa. Emulator Android Pixel 9 Pro terdaftar. Skenario penerimaan empat peran, kamera, dan akses data belum dijalankan.

## Urutan kerja setelah persetujuan

1. **U1 — Shell dan layar bersama.** Pakai ulang form dan layanan autentikasi. Satukan pengalihan, verifikasi kontrak akun/claim dan penolakan akun nonaktif, lalu terapkan tema biru, komponen bersama, serta navigasi responsif. Profil dan Notifikasi bergantung pada skema data dan Rules penerima.
2. **U2 — Admin.** Bangun layar Data Master dan jadwal sebagai sumber data untuk sesi; verifikasi operasi akun dan pencegahan jadwal bentrok.
3. **U3–U4 — Absensi.** Hubungkan alur buka/tutup sesi Guru sebelum menguji alur Scan → Konfirmasi → Hasil Siswa, Izin/Sakit dan riwayat. Verifikasi callable/Rules/indeks yang dipakai di emulator sebelum menerima alur tersebut.
4. **U5 — Rekap dan Kepala Sekolah.** Terapkan cakupan akses, filter, hitungan, statistik, ekspor dan rapor memakai data absensi yang tervalidasi.
5. **U6 — Verifikasi akhir.** Jalankan ulang analisis dan tes, cek keadaan antarmuka, ukuran 360/1366 px, keyboard, kamera web/Android dan uji QR layar penuh.

Keputusan terbuka yang memengaruhi U1 ialah kode warna biru, identitas username/email dan pemilih role. Untuk fase berikutnya, PRD mencatat keputusan durasi QR dan batas terlambat, paket Firebase, formula persentase dan ambang kelompok, akses/menu kelas wali, format rapor, lampiran F-10, serta QR berputar. Audit ini tidak menetapkan pilihan tersebut.
