# Sistem Absensi QR MA Nurul Falah

Aplikasi Flutter dengan Firebase Auth, Firestore, dan Cloud Functions. Mode demo memakai emulator di komputer lokal dengan akun, kelas, jadwal, notifikasi, dan riwayat absensi dummy.

## Jalankan demo

Siapkan Flutter, Node.js 22 atau yang kompatibel, Java, dan Firebase CLI. Jalankan dari direktori proyek. Biarkan terminal pertama terbuka.

```powershell
flutter pub get
npm.cmd ci --prefix functions
npm.cmd run build --prefix functions
firebase.cmd emulators:start --only auth,firestore,functions,storage --project demo-absensi-u1
```

Di terminal kedua, isi data dummy dan buka aplikasi di Chrome.

```powershell
node test/firebase/seed.mjs --demo
flutter run -d chrome
```

Untuk Android Emulator, ganti perintah terakhir dengan `flutter run -d emulator-5554` atau ID perangkat yang ditampilkan oleh `flutter devices`. Alamat emulator Firebase dipilih otomatis untuk Chrome dan Android Emulator.

### Debug dari VS Code atau PowerShell

Di **Run and Debug**, pilih **Absensi Demo - Web Chrome**, **Absensi Demo - Android Emulator**, atau **Absensi Demo - HP via USB**, lalu tekan **F5**. Untuk Android Emulator, buka perangkat virtual dari Android Studio. Untuk HP, sambungkan kabel dan setujui USB debugging.

Dari PowerShell, pilih salah satu target berikut.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ./scripts/run-demo.ps1 -Target Web
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ./scripts/run-demo.ps1 -Target Emulator
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ./scripts/run-demo.ps1 -Target Phone
```

Launcher menyiapkan Firebase Emulator dan mengisi data contoh pada database baru. Untuk HP, launcher juga menyiapkan koneksi USB. Biarkan komputer dan USB terhubung selama demo. Gunakan `-DeviceId` dari `adb devices` jika beberapa perangkat terhubung atau ID perangkat berubah.

Pada komputer pengembangan ini, tugas Windows **SIA MA Nurul Falah - Firebase Demo** mulai saat login Windows dan menjaga backend tetap aktif secara terpisah dari IDE. Tugas juga memulihkan koneksi USB pada HP yang terdaftar. Dengan tugas aktif, `flutter run` biasa dapat dipakai.

| Username | Peran |
| --- | --- |
| `admin` | Admin |
| `guru`, `guru2` | Guru di dua kelas berbeda |
| `siswa`, `siswa2` | Siswa kelas XI Uji |
| `siswa3` | Siswa kelas XI B |
| `kepsek` | Kepala Sekolah |
| `nonaktif` | Siswa untuk uji penolakan akses |

Kata sandi awal semua akun dummy adalah `ujiSandi123`. Akun `guru` dapat membuka sesi dari menu **Absensi QR** pada tanggal dan jam sesuai jadwal. Gunakan kamera saat tersedia, atau pilih **Salin kode demo** lalu tempel kode di menu **Pindai QR** pada sesi login siswa. Buka jendela browser terpisah atau mode penyamaran agar kedua akun dapat dipakai bersamaan. Setiap jadwal memiliki satu sesi per hari.

## APK Android produksi

Jalankan `flutter build apk --release --target-platform android-arm64 --dart-define=ABSENSI_DEMO=false`. Gradle membaca konfigurasi kunci release dari `%LOCALAPPDATA%/SiaNurulFalah/Signing/key.properties` atau `android/key.properties`. Simpan kunci yang sama untuk pembaruan APK berikutnya. Aplikasi release memakai Firebase produksi melalui internet.

## Verifikasi

```powershell
flutter analyze
flutter test test
flutter test integration_test/u1_flow_test.dart -d emulator-5554
```

Admin dapat memilih tanggal satu kali atau jadwal mingguan di **Data Master > Jadwal**, lalu mengatur jam mulai dan selesai dalam WIB. Penugasan satu atau dua mata pelajaran ada di **Data Master > Guru**.

Untuk menguji kontrak backend secara lengkap, mulai emulator yang baru, isi fixture dengan `node test/firebase/seed.mjs --fixture`, lalu jalankan `node test/firebase/demo_smoke.mjs` pada Senin–Sabtu. Tes ini membuat akun dan mencatat serta menutup sesi dummy. Jalankan tes integrasi Flutter dengan seed dasar (`node test/firebase/seed.mjs`). Gunakan `--demo` untuk data contoh aplikasi dengan 28 siswa dan enam kelas X, XI, XII IPA/IPS.

Demo memakai penutupan saat sesi kedaluwarsa dibuka atau daftar sesi disegarkan. Kode Cloud Scheduler tersedia untuk produksi. Guru dapat memperpanjang QR hingga 60 menit total tanpa melewati jam selesai pelajaran. QR berubah tiap 10 detik selama layar sesi terbuka.

Admin dapat mengunduh templat impor dari **Data Master → Siswa**. Isi NISN sebagai teks 10 angka, pilih L/P, dan gunakan ID kelas dari tab **Referensi kelas**. Lampiran Izin/Sakit dapat berupa PDF, JPG, atau PNG hingga 2 MB. Push perangkat tersedia di layar Notifikasi pada build Android produksi. Lihat `docs/ASSUMPTIONS.md` untuk keputusan implementasi dan status produksi.
