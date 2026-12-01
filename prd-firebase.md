# PRD + Prompt Pembuatan — Sistem Informasi Absensi Siswa MA Nurul Falah (QR Code)

**Stack:** Flutter (Dart) untuk Web + Android + iOS · Firebase (Auth, Firestore, Cloud Functions, Hosting, Cloud Messaging)
**Sumber kebutuhan:** SRS, Laporan UTS RPL, dan Desain Sistem (ERD, flowchart, aturan absensi) milik Apep Barokah.
**Konvensi:** **[Usulan]** = rancangan teknis yang tidak ada di dokumen sumber. **[Perlu keputusan]** = tanyakan ke pemilik proyek sebelum mengerjakan bagian itu.

---

## 0. Cara memakai dokumen ini

Tempel seluruh dokumen ini sebagai instruksi awal ke agen pemrograman AI (Claude Code, Cursor, dll.), lalu minta dikerjakan **per fase** (bagian 15), satu fase per sesi. Setelah tiap fase, jalankan *Definition of Done* fase tersebut sebelum lanjut.

Perintah pembuka yang disarankan:

> Baca `prd-firebase.md` sampai habis. Kerjakan **Fase 0** saja. Jangan mengerjakan fase lain. Berhenti dan laporkan jika ada item **[Perlu keputusan]** yang menghalangi.

## 1. Peran dan aturan kerja untuk agen AI

Kamu adalah senior mobile/full-stack engineer (Flutter + Firebase). Aturan kerja:

1. Ikuti PRD ini. Jangan menambah fitur di luar lingkup (bagian 3.2).
2. **Semua validasi absensi dilakukan di server (Cloud Functions + Security Rules), bukan di klien.** Klien hanya menampilkan hasil.
3. Klien **tidak boleh** menulis langsung ke koleksi `absensi` dan `sesi_absensi`.
4. Teks antarmuka berbahasa Indonesia, kalimat sederhana, tombol berupa kata kerja ("Masuk", "Buat QR absensi", "Konfirmasi kehadiran"). Pesan error menjelaskan apa yang salah dan cara memperbaikinya.
5. Waktu disimpan sebagai Firestore `Timestamp` (UTC) dan ditampilkan dalam WIB (Asia/Jakarta).
6. Jangan menaruh rahasia (service account, kunci privat) di repo. Konfigurasi klien Firebase boleh ada di repo; yang melindungi data adalah Security Rules.
7. Gunakan versi stabil terbaru tiap paket (cek pub.dev dan npm saat mengerjakan); jangan menebak nomor versi.
8. Setiap fase harus bisa dijalankan (`flutter run`, emulator Firebase) dan lolos tes sebelum dianggap selesai.
9. Bila dokumen ini ambigu, pilih opsi paling sederhana, catat asumsinya di `docs/ASSUMPTIONS.md`, lalu lanjut.

## 2. Ringkasan produk

Absensi siswa MA Nurul Falah saat ini manual: rawan salah tulis, data hilang, rekap lambat. Sistem ini menggantikannya: **guru membuat sesi absensi dan menampilkan QR Code; siswa memindai QR dengan ponsel; data tersimpan terpusat; rekap dan laporan tersusun otomatis** (ekspor PDF/Excel). Admin dan kepala sekolah memakai versi web; guru dan siswa terutama memakai ponsel.

## 3. Ruang lingkup

### 3.1 Dalam lingkup
- Login berbasis peran: Admin, Guru, Siswa, Kepala Sekolah.
- Data master: siswa, guru, kelas, mata pelajaran, jadwal, akun.
- Sesi absensi + QR Code (guru), scan + konfirmasi (siswa).
- Status: Hadir, Terlambat, Izin, Sakit, Alpa.
- Rekap (harian, bulanan, semester), persentase kehadiran, ekspor PDF/Excel.
- Notifikasi dalam aplikasi (push opsional).

### 3.2 Di luar lingkup
- Nilai akademik dan administrasi keuangan.
- Absensi guru/karyawan.
- Pendaftaran akun mandiri oleh siswa (akun dibuat Admin).
- Login Google/SSO.

## 4. Pengguna dan hak akses

| Peran | Platform utama | Boleh |
|---|---|---|
| **Admin** | Web | Kelola semua data master dan akun; lihat semua rekap; ekspor; input Izin/Sakit |
| **Guru** | Mobile (web boleh) | Lihat jadwal sendiri; buat dan tutup sesi QR; lihat rekap kelas yang diajar; input Izin/Sakit |
| **Siswa** | Mobile | Scan QR; lihat jadwal kelasnya, riwayat dan status kehadiran sendiri, notifikasi |
| **Kepala Sekolah** | Web/mobile | Lihat laporan dan statistik semua kelas (read-only) |

Wali Kelas: **[Usulan]** bukan peran sendiri, melainkan atribut guru (`wali_kelas_id_kelas`) yang membuka akses baca rekap kelas tersebut.

## 5. Tech stack (tetap)

| Lapisan | Pilihan |
|---|---|
| Klien | Flutter + Dart, satu codebase untuk web, Android, iOS |
| State | `flutter_riverpod` |
| Navigasi | `go_router` dengan *guard* peran |
| Firebase klien | `firebase_core`, `firebase_auth`, `cloud_firestore`, `cloud_functions`, `firebase_messaging` (opsional) |
| Scan / tampil QR | `mobile_scanner` / `qr_flutter` |
| Ekspor | `pdf` + `printing`, `excel`, `share_plus` |
| Grafik | `fl_chart` |
| Backend | Cloud Functions for Firebase (TypeScript, callable + scheduled) |
| Database | Cloud Firestore |
| Hosting web | Firebase Hosting |
| Dev & tes | Firebase Emulator Suite, `flutterfire configure` |

**Catatan biaya/paket [Perlu keputusan]:** Cloud Functions umumnya mensyaratkan paket **Blaze** (bayar sesuai pemakaian, ada kuota gratis). Verifikasi syarat dan kuota di dokumentasi Firebase terkini sebelum memutuskan. Jika sekolah hanya mau paket gratis (Spark), gunakan **Mode Tanpa Functions** (bagian 16, opsi B) dengan konsekuensi yang dijelaskan di sana.

## 6. Arsitektur

```
Flutter App (web / Android / iOS)
   │  Firebase Auth (login)         │ Callable Functions (aksi sensitif)
   │  Firestore (baca data)         │
   ▼                                ▼
Firestore  ◄───────── Cloud Functions (Admin SDK: validasi, tulis absensi,
Security Rules                         buat akun, tutup sesi, auto-Alpa)
```

Prinsip: **baca langsung dari Firestore (dibatasi Rules); tulis sensitif lewat Functions.**

## 7. Model data Firestore

Nama field mengikuti ERD agar mudah dipetakan. ID dokumen disebut di judul.

| Koleksi / dokumen | Field |
|---|---|
| `users/{uid}` | username, nama, role (`admin`/`guru`/`siswa`/`kepala_sekolah`), status (`aktif`/`nonaktif`), dibuat_pada |
| `siswa/{id_siswa}` | uid, nisn, nis (opsional), nama_siswa, jenis_kelamin, alamat, id_kelas, nama_ortu, no_hp_ortu |
| `guru/{id_guru}` | uid, nip, nama_guru, no_hp, wali_kelas_id_kelas (opsional) |
| `kelas/{id_kelas}` | nama_kelas, jurusan, tingkat |
| `mata_pelajaran/{id_mapel}` | nama_mapel |
| `jadwal/{id_jadwal}` | id_kelas, id_guru, id_mapel, hari, jam_mulai, jam_selesai |
| `sesi_absensi/{id_sesi}` | id_jadwal, id_kelas, id_guru, id_mapel (denormalisasi untuk query), tanggal, jam_dibuka, batas_tepat_waktu, jam_ditutup, status_sesi (`aktif`/`ditutup`) |
| `sesi_absensi/{id_sesi}/rahasia/token` | token (acak) — **hanya Functions yang membaca/menulis** |
| `absensi/{id_sesi}_{id_siswa}` | id_sesi, id_siswa, id_kelas, id_guru, id_mapel, tanggal, jam_absen (server timestamp), status_absensi (`hadir`/`terlambat`/`izin`/`sakit`/`alpa`), keterangan, dicatat_oleh (`siswa`/`guru`/`admin`/`sistem`), dikunci (bool) |
| `notifikasi/{id}` | uid_penerima, judul, isi, dibaca, waktu |

Catatan desain:
- **ID absensi = `{id_sesi}_{id_siswa}`** sehingga satu siswa otomatis hanya punya satu catatan per sesi (aturan BR-3).
- Token QR disimpan di subdokumen terpisah agar siswa tidak bisa membacanya dari dokumen sesi dan mengabsen tanpa memindai.
- Siapkan indeks komposit untuk query rekap (kelas + tanggal, siswa + tanggal, mapel + tanggal); biarkan Firestore menyarankan indeks lewat pesan error dan simpan di `firestore.indexes.json`.

## 8. Autentikasi dan peran

- Firebase Auth **Email/Password**. Aplikasi menampilkan kolom **Username**; di belakang layar username diubah menjadi email sintetis `username@absensi.local` **[Usulan]**. Jika sekolah punya email resmi, ganti dengan email asli **[Perlu keputusan]**.
- **Peran disimpan sebagai custom claim** (`role`) pada token, diatur Functions saat akun dibuat. Rules dan klien membaca peran dari token.
- Akun dibuat **hanya oleh Admin** lewat callable `buatAkun` (klien tidak bisa membuat akun lain tanpa keluar dari sesi sendiri). Admin bisa mereset kata sandi dan menonaktifkan akun.
- Akun `nonaktif` ditolak oleh Rules dan Functions.

## 9. Cloud Functions (spesifikasi)

Semua *callable* memeriksa: pengguna login, akun aktif, peran sesuai. Validasi input memakai skema (mis. Zod). Kembalikan kode error yang jelas.

| Function | Pemanggil | Tugas |
|---|---|---|
| `buatAkun` | Admin | Buat user Auth + dokumen `users` + set custom claim; opsional buat profil siswa/guru |
| `buatSesi` | Guru | Pastikan jadwal milik guru tsb dan sesuai hari/jam; buat `sesi_absensi` + token acak (kriptografis); atur `batas_tepat_waktu` dan `jam_ditutup` dari durasi yang dipilih; kembalikan `id_sesi` + token untuk dirender sebagai QR |
| `validasiQr` | Siswa | Terima `{id_sesi, token}`. Cek: sesi ada dan `aktif`, waktu sekarang ≤ `jam_ditutup`, token cocok, siswa terdaftar di `id_kelas` sesi (BR-1), belum ada catatan (BR-3). Kembalikan detail sesi (mapel, kelas, guru, waktu) dan status yang *akan* dicatat. **Tidak menulis.** |
| `konfirmasiAbsensi` | Siswa | Ulangi semua validasi `validasiQr` di dalam **transaksi**, lalu tulis `absensi` dengan `jam_absen` = waktu server; status `hadir` jika ≤ `batas_tepat_waktu`, selain itu `terlambat` |
| `tutupSesi` | Guru pemilik sesi | Set `ditutup`; buat catatan `alpa` untuk semua siswa kelas yang belum punya catatan (kecuali yang sudah Izin/Sakit); kunci data (`dikunci`) |
| `inputIzinSakit` | Guru / Admin | Buat atau ubah catatan siswa menjadi `izin`/`sakit` + keterangan, selama belum dikunci |
| `tutupSesiOtomatis` | Terjadwal (tiap beberapa menit) | Tutup sesi yang melewati `jam_ditutup` tetapi lupa ditutup guru, dengan logika yang sama seperti `tutupSesi` |
| `kirimNotifikasi` | Internal | Tulis dokumen `notifikasi`; push opsional |

**[Perlu keputusan]** Default `batas_tepat_waktu`: usulan 15 menit setelah sesi dibuka, bisa diubah guru saat membuat sesi. Default durasi QR: usulan 10 menit; pilihan 5/10/15/30.

**[Usulan] QR berputar (anti titip absen):** token diperbarui berkala selama sesi (mis. tiap 30 detik) oleh Function terjadwal atau callable `perbaruiToken` yang dipanggil layar guru; `validasiQr` menerima token saat ini dan token sebelumnya (toleransi jeda). Implementasikan di Fase 6 bila waktu ada.

## 10. Security Rules (persyaratan)

Tulis `firestore.rules` yang memenuhi tabel berikut, lalu **tes dengan emulator** (`@firebase/rules-unit-testing`). Default semua koleksi: tolak.

| Koleksi | Baca | Tulis |
|---|---|---|
| `users` | Pemilik dokumen; Admin | Admin (via Functions untuk pembuatan akun) |
| `siswa`, `guru`, `kelas`, `mata_pelajaran`, `jadwal` | Pengguna login sesuai kebutuhan (siswa: hanya data kelas/jadwalnya dan profilnya sendiri; guru: jadwal sendiri + siswa kelas yang diajar; admin/kepsek: semua) | Admin saja |
| `sesi_absensi` | Guru pemilik; Admin; Kepsek; siswa kelas terkait (tanpa subkoleksi `rahasia`) | **Tidak ada dari klien** (hanya Functions) |
| `sesi_absensi/*/rahasia` | **Tidak ada dari klien** | **Tidak ada dari klien** |
| `absensi` | Siswa: milik sendiri; Guru: sesi yang ia ampu; Wali kelas: kelasnya; Admin/Kepsek: semua | **Tidak ada dari klien** |
| `notifikasi` | Penerima | Penerima hanya boleh mengubah `dibaca`; selain itu tidak ada |

Tes minimum yang harus lolos:
- Siswa A tidak bisa membaca absensi siswa B.
- Siswa tidak bisa menulis/menghapus `absensi` atau membaca `rahasia/token`.
- Guru tidak bisa melihat rekap kelas yang tidak ia ajar.
- Akun `nonaktif` ditolak.

## 11. Aturan bisnis absensi

| Kode | Aturan |
|---|---|
| BR-1 | Siswa hanya bisa absen pada sesi kelasnya, sesuai jadwal yang sedang berlangsung |
| BR-2 | QR hanya berlaku selama durasi yang ditentukan guru |
| BR-3 | Satu siswa satu catatan per sesi |
| BR-4 | Scan setelah `batas_tepat_waktu` → Terlambat |
| BR-5 | Tidak scan sampai sesi ditutup → Alpa |
| BR-6 | Izin/Sakit hanya diinput guru atau admin dengan keterangan |
| BR-7 | Data yang sudah dikunci tidak dapat diubah siswa |
| BR-8 | Laporan hanya dapat diakses pengguna yang berhak |

## 12. Kebutuhan fungsional

| Kode | Kebutuhan | Fase |
|---|---|---|
| FR-01 | Login username + kata sandi; arahkan ke dashboard sesuai peran; pesan error jelas | 1 |
| FR-02 | Guard rute berdasarkan peran; logout | 1 |
| FR-03 | CRUD + pencarian siswa (NISN, kelas, alamat, data orang tua) | 2 |
| FR-04 | CRUD guru, kelas, mata pelajaran | 2 |
| FR-05 | Susun jadwal (kelas + mapel + guru + hari + jam) | 2 |
| FR-06 | Kelola akun: buat, reset kata sandi, aktif/nonaktif | 2 |
| FR-07 | Guru melihat jadwal mengajar hari ini | 3 |
| FR-08 | Guru membuat sesi (pilih jadwal, durasi QR) dan melihat QR | 3 |
| FR-09 | Guru menutup sesi; melihat siapa saja yang sudah/belum absen secara langsung | 3 |
| FR-10 | Siswa scan QR → lihat detail sesi → konfirmasi kehadiran | 4 |
| FR-11 | Penolakan jelas: QR kedaluwarsa, bukan kelasnya, sudah absen | 4 |
| FR-12 | Status Terlambat otomatis; Alpa otomatis saat sesi ditutup | 4 |
| FR-13 | Guru/Admin input Izin/Sakit | 4 |
| FR-14 | Riwayat dan status kehadiran siswa; jadwal siswa | 4 |
| FR-15 | Rekap harian/bulanan/semester dengan filter (rentang, kelas/mapel, status) | 5 |
| FR-16 | Persentase kehadiran otomatis; pengelompokan siswa menurut tingkat kehadiran | 5 |
| FR-17 | Ekspor PDF dan Excel (PDF dengan kolom tanda tangan wali kelas dan kepala sekolah) | 5 |
| FR-18 | Notifikasi dalam aplikasi; push opsional | 6 |
| FR-19 | Profil pengguna | 6 |

## 13. Antarmuka dan pengalaman pengguna

Acuan visual: Edlink (bersih, putih, aksen hijau, mudah dipahami) — **ambil prinsip tata letaknya, jangan menyalin logo/aset/teks merek**.

- **Login:** layar lebar = dua kolom (kiri panel pesan singkat, kanan form); layar sempit = hanya form. Kolom Username, Kata sandi (tombol lihat/sembunyi), tombol hijau "Masuk", pesan error di bawah kolom.
- **Navigasi:** layar ≥ 800 px memakai sidebar (`NavigationRail`), layar sempit memakai bar bawah (`NavigationBar`). Menu per peran:
  - Admin: Beranda, Data Master, Rekap, Profil
  - Guru: Beranda, Buat QR, Rekap, Profil
  - Siswa: Beranda, Scan QR, Riwayat, Profil
  - Kepala Sekolah: Beranda, Rekap, Profil
- **Warna:** identitas hijau (`#1A7F37`) di atas putih. Warna status: Hadir hijau, Terlambat oranye, Izin biru muda, Sakit ungu, Alpa merah. Jangan mengandalkan warna saja; sertakan label teks.
- **Kualitas dasar:** responsif dari ponsel hingga desktop, fokus keyboard terlihat, ukuran target sentuh memadai, kontras teks cukup, ada keadaan *loading*, *kosong* (beri arahan tindakan), dan *error*.
- **Scan di web:** butuh HTTPS dan izin kamera; sediakan pesan bantuan jika izin ditolak.

## 14. Struktur proyek

```
absensi_nurul_falah/
├─ lib/
│  ├─ core/            # tema, router, util waktu WIB, error handling
│  ├─ data/            # repository Firestore + pemanggil Functions
│  ├─ features/
│  │  ├─ auth/  ├─ master_data/  ├─ jadwal/  ├─ sesi_qr/
│  │  ├─ scan/  ├─ rekap/        ├─ notifikasi/  └─ profil/
│  └─ main.dart
├─ functions/          # TypeScript: src/{auth,sesi,absensi,scheduler}.ts
├─ firestore.rules
├─ firestore.indexes.json
├─ firebase.json
├─ test/               # widget + unit test Flutter
├─ functions/test/     # tes Functions (emulator)
├─ rules_test/         # tes Security Rules
└─ docs/ASSUMPTIONS.md
```

Satu folder per fitur, di dalamnya dipisah `data` / `domain` / `presentation`.

## 15. Fase pengembangan dan Definition of Done

| Fase | Isi | Definition of Done |
|---|---|---|
| **0. Fondasi** | Proyek Flutter (web+Android+iOS), `flutterfire configure`, emulator Auth/Firestore/Functions, tema, router, struktur folder, CI dasar (lint + tes) | `flutter run -d chrome` tampil; emulator berjalan; `flutter analyze` bersih |
| **1. Auth & peran** | Login, custom claims, guard rute, shell navigasi per peran, `buatAkun` | Empat peran bisa login dan melihat menu masing-masing; akun nonaktif ditolak; tes Rules dasar lolos |
| **2. Data master** | CRUD siswa/guru/kelas/mapel/jadwal/akun (Admin, web) | Data tersimpan di Firestore; pencarian bekerja; hanya Admin bisa menulis (teruji) |
| **3. Sesi & QR** | `buatSesi`, tampil QR, daftar hadir langsung, `tutupSesi`, `tutupSesiOtomatis` | Guru membuat sesi; QR tampil; sesi tertutup memunculkan Alpa untuk yang belum scan |
| **4. Scan & absensi** | `validasiQr`, `konfirmasiAbsensi`, Izin/Sakit, riwayat siswa | Semua skenario di bagian 17 lolos (emulator) |
| **5. Rekap & laporan** | Filter, persentase, kelompok kehadiran, ekspor PDF/Excel | Rekap sama dengan data sumber; file PDF/Excel terbuka dan isinya benar |
| **6. Penyempurnaan & rilis** | Notifikasi, profil, QR berputar (opsional), deploy Hosting, build Android/iOS | Web live di Firebase Hosting; APK dapat dipasang; daftar periksa rilis lolos |

## 16. Opsi paket Firebase

- **Opsi A (disarankan): Blaze + Cloud Functions.** Semua logika di bagian 9 berjalan di server. Paling aman dan paling mudah diaudit.
- **Opsi B: Spark tanpa Functions [Usulan, kompromi].** Semua tulis dilakukan klien, dibatasi Security Rules yang memakai `request.time` dan pencarian dokumen (`get`/`exists`) untuk memeriksa sesi aktif, kelas siswa, dan ID absensi deterministik. Konsekuensi: aturan jadi rumit dan sulit dites; token QR tidak bisa dirahasiakan sebaik opsi A; **Alpa dihitung saat laporan dibuat** (siswa tanpa catatan pada sesi yang sudah ditutup), bukan ditulis otomatis; tidak ada pembuatan akun oleh Admin tanpa keluar sesi (butuh solusi alternatif). Pilih opsi ini hanya bila biaya benar-benar menjadi penghalang.

## 17. Skenario uji penerimaan (wajib lolos)

| # | Skenario | Hasil yang diharapkan |
|---|---|---|
| 1 | Login benar / salah | Masuk ke dashboard sesuai peran / pesan "gagal" yang jelas |
| 2 | Guru membuat sesi durasi 10 menit | QR tampil; dokumen sesi `aktif` |
| 3 | Siswa kelas yang benar scan tepat waktu | Detail tampil → konfirmasi → catatan `hadir` |
| 4 | Scan setelah `batas_tepat_waktu` | Catatan `terlambat` |
| 5 | Scan setelah `jam_ditutup` | Ditolak: QR kedaluwarsa |
| 6 | Scan dua kali di sesi yang sama | Kedua ditolak; tidak ada catatan ganda |
| 7 | Siswa kelas lain scan QR ini | Ditolak: bukan kelasnya |
| 8 | Siswa mencoba menulis `absensi` langsung dari klien | Ditolak oleh Rules |
| 9 | Siswa mencoba membaca `rahasia/token` | Ditolak oleh Rules |
| 10 | Guru menutup sesi | Siswa yang belum scan menjadi `alpa`; data `dikunci` |
| 11 | Guru lupa menutup sesi | `tutupSesiOtomatis` menutupnya setelah `jam_ditutup` |
| 12 | Guru input Izin/Sakit sebelum sesi dikunci | Tercatat dengan keterangan; setelah dikunci ditolak |
| 13 | Guru A membuka rekap kelas guru B | Ditolak |
| 14 | Ekspor Excel dan PDF | Isi sama dengan rekap di layar |
| 15 | Akun dinonaktifkan | Tidak bisa login dan semua pemanggilan Functions ditolak |

## 18. Kebutuhan non-fungsional

| Kode | Kebutuhan |
|---|---|
| NF-01 | Keamanan data lewat peran (custom claims) + Security Rules; HTTPS (default Firebase) |
| NF-02 | Data akurat dan konsisten: transaksi saat menulis absensi, ID deterministik, waktu dari server |
| NF-03 | Antarmuka mudah dipahami (bagian 13) |
| NF-04 | Alur scan → konfirmasi selesai dalam hitungan detik pada koneksi normal |
| NF-05 | Mudah dipelihara: kode modular per fitur, tes otomatis, ekspor/backup Firestore terjadwal **[Usulan]** |
| NF-06 | Sesuai administrasi pendidikan Indonesia: laporan rapor + kolom tanda tangan wali kelas dan kepala sekolah |
| NF-07 | Privasi: data pribadi siswa hanya terbaca pihak berhak; jangan simpan data lokasi/biometrik |

## 19. Risiko

| Risiko | Mitigasi |
|---|---|
| Titip absen lewat foto QR | Token acak per sesi, QR berputar, validasi kelas siswa |
| Siswa tanpa ponsel / kamera rusak | Guru/Admin mengisi kehadiran manual |
| Koneksi buruk saat scan | Pesan error jelas, tombol coba lagi; scan butuh koneksi (tidak ada mode offline pada v1) |
| Kuota/biaya Firebase | Batasi query (filter + paginasi), pantau penggunaan, siapkan anggaran/peringatan |
| Aturan Firestore salah → data bocor | Default tolak, tes Rules otomatis di CI |
| Izin kamera ditolak (terutama web/iOS) | Layar bantuan izin kamera |

## 20. Pertanyaan terbuka

1. Paket Firebase: Blaze (opsi A) atau Spark (opsi B)?
2. Username sintetis `@absensi.local` atau email asli?
3. Berapa default batas "Terlambat" dan durasi QR?
4. Apakah QR berputar dikerjakan di versi pertama?
5. Wali kelas cukup sebagai atribut guru?
6. Format laporan rapor dan template tanda tangan resmi dari sekolah?
7. Platform target: Android saja, atau juga iOS (butuh akun Apple Developer dan perangkat Mac untuk build)?
8. Apakah ada validasi lokasi/jaringan sekolah?

## 21. Lampiran: pemetaan ke dokumen sumber

| Bagian | Sumber |
|---|---|
| Masalah, tujuan, ruang lingkup | Laporan UTS Bab I; SRS Bab I |
| Peran dan hak akses | SRS 2.2, 3.2; PPTX slide 16 |
| Kebutuhan fungsional/non-fungsional | SRS 3.3–3.4 (F-01–F-10, NF-01–NF-06) |
| Aturan absensi (BR-1–BR-8) | PPTX slide 16 |
| Model data | ERD dan tabel database, PPTX slide 5–7 |
| Alur guru/siswa/rekap | PPTX slide 9–15 |
| Warna status dan menu | PPTX slide 8 |

**Perubahan dari PRD sebelumnya:** backend diganti dari Express + MySQL menjadi **Firebase**. Konsekuensinya: tabel relasional jadi koleksi Firestore, validasi dipindah ke Cloud Functions + Security Rules, dan ditambahkan keputusan paket Firebase (bagian 16).
