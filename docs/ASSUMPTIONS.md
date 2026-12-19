# Asumsi implementasi

## Migrasi Supabase (Desember 2026)

Bagian ini menggantikan keterangan Firebase di bawahnya, yang disimpan sebagai riwayat.

- Aplikasi tidak membaca atau menulis tabel langsung. Semua lewat fungsi SQL yang memeriksa peran, status akun, dan cakupan kelas.
- Daftar hadir diperbarui tiap 5 detik. Status akun dan jumlah notifikasi diperiksa tiap 45 detik. Cara ini menghindari batas koneksi realtime paket gratis.
- Notifikasi dalam aplikasi tetap ada. Push ke perangkat dilepas pada versi ini.
- Beranda dihitung di database. Rekap rinci dibatasi 60.000 catatan per permintaan.
- Sesi kedaluwarsa ditutup tiap 2 menit oleh `pg_cron`, dan saat daftar sesi dibuka.
- Data Firebase tidak disalin otomatis.

## Fase U1

- Tema memakai biru `#1565C0` dari PRD UI/UX, dengan font bawaan Flutter. Peran dipilih otomatis dari akun sesudah masuk.
- Login menerima username yang dipetakan ke `@absensi.local`. Akun lama dengan email asli tetap dapat masuk menggunakan alamat email lengkap. Kata sandi diteruskan apa adanya.
- Aplikasi mengutamakan custom claim `role`. Jika claim belum dibuat, role dengan nilai yang dikenali pada dokumen `users/{uid}` dipakai untuk kompatibilitas. Dokumen akun wajib ada. Dokumen lama tanpa `status` tetap diterima, sedangkan `nonaktif` ditolak. Perubahan status dipantau ketika sesi berjalan. Izinkan fallback ini hanya selama aturan server melindungi penulisan profil dari klien tanpa hak.
- App Web didaftarkan pada proyek `sia-ma-nurul-falah`. Konfigurasi klien Web berada di `lib/firebase_web_options.dart`. Inisialisasi native tetap mengikuti konfigurasi platform.
- Indeks komposit `notifikasi` untuk filter penerima dan urutan waktu terbaru sudah ditambahkan pada proyek Firebase. Definisinya disimpan di `firestore.indexes.json`.
- Audit Rules aktif menemukan aturan mode uji yang mengizinkan baca dan tulis tanpa autentikasi hingga 29 Desember 2026, dengan tanggal dievaluasi dalam UTC. Rules baru ada di `firestore.rules` dan dipakai oleh emulator. Penerapan ke produksi memerlukan persetujuan terpisah dan pemeriksaan kompatibilitas akun lama.

### Menjalankan verifikasi U1

Jalankan `flutter analyze` dan `flutter test test`. Untuk uji integrasi, jalankan emulator Android dan mulai Firebase Emulator Suite dari folder proyek. Skrip `seed.mjs` mengembalikan akun dan notifikasi contoh ke keadaan awal pada emulator lokal.

```powershell
npm.cmd run build --prefix functions
firebase.cmd emulators:start --only auth,firestore,functions,storage --project demo-absensi-u1
```

Di terminal lain, isi data contoh lalu jalankan tes pada emulator Android.

```powershell
node test/firebase/seed.mjs --demo
flutter test integration_test/u1_flow_test.dart -d emulator-5554
```

Verifikasi U1 lulus dengan Firebase Emulator Suite di Android, mencakup login empat peran, penolakan sandi salah dan akun nonaktif, guard rute, navigasi pada 360 dan 1366 piksel, Profil, ganti sandi, keluar, serta notifikasi satu per satu dan sekaligus. Peluncuran Chrome lokal, analisis statis, dan tiga tes Flutter juga berhasil.

## Demo fitur absensi dan rekap

- Build standar memakai proyek emulator `demo-absensi-u1`. Seed hanya mengakses `127.0.0.1` dan membuat data dummy. Jadwal Senin–Sabtu dibuat 00.00–23.59 WIB agar QR dapat didemokan sepanjang hari. Produksi tetap memerlukan konfigurasi, data, Rules, indeks, dan Functions yang disetujui.
- Satu sesi dapat dibuat per jadwal dan tanggal WIB. Durasi awal QR 10 menit dan batas tepat waktu 5 menit agar Hadir maupun Terlambat dapat didemokan. Sesi juga dibatasi oleh jam selesai jadwal.
- Persentase = (Hadir + Terlambat) ÷ seluruh catatan yang ditampilkan. Izin dan Sakit masuk penyebut. Ambang demo adalah Baik ≥90%, Perlu perhatian ≥75%, dan Rawan <75%.
- Firebase Emulator menutup sesi kedaluwarsa ketika daftar sesi atau detail sesi dimuat. Trigger Cloud Scheduler dua menit tersedia di kode untuk lingkungan cloud. QR berputar tiap 10 detik dengan toleransi jaringan hingga 2 detik. Bukti pindai hanya berlaku untuk akun pemindai selama paling lama 30 detik. Perpanjangan maksimal lima menit per tindakan dan dibatasi jam pelajaran serta durasi total 60 menit.
- Push perangkat disiapkan untuk Android produksi melalui Firebase Cloud Messaging dan memerlukan izin pengguna. Lampiran Izin/Sakit disimpan privat di Cloud Storage dan dibuka melalui callable dengan pemeriksaan peran serta cakupan catatan.
- Rapor demo memakai kop teks dan kolom tanda tangan Wali Kelas serta Kepala Sekolah. Format sekolah dapat ditambahkan ketika tersedia.

## Status rilis produksi

Proyek `sia-ma-nurul-falah` mengembalikan `billingEnabled=false` dan Cloud Functions API belum aktif. Penagihan Blaze serta bucket Cloud Storage harus tersedia sebelum rilis backend. Firebase Hosting memiliki konfigurasi build produksi terpisah. Saat penagihan tersedia, verifikasi profil dan cakupan akun lama, lalu deploy sebagai satu rilis dengan konfigurasi berikut.

```powershell
npm.cmd ci --prefix functions
npm.cmd run build --prefix functions
flutter build web --dart-define=ABSENSI_DEMO=false
firebase.cmd deploy --only functions,firestore,storage,hosting --project sia-ma-nurul-falah --non-interactive
```

Seed hanya untuk emulator dan tidak dipakai saat rilis. Penyegaran visual memakai frame PNG ekspor Figma yang diberikan pengguna. Logo resmi dipakai di login, header, dan kop PDF. Peran login tetap diperoleh dari akun agar pilihan tampilan tidak mengubah hak akses.
