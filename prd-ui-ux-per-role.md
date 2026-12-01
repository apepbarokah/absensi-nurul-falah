# PRD + Prompt — UI/UX dan Fitur per Role
## Sistem Informasi Absensi Siswa MA Nurul Falah (QR Code)

**Stack (sudah terpasang):** Flutter (Dart) Web + Android + iOS · Firebase (Auth, Firestore, Cloud Functions, Hosting)
**Dokumen pendamping:** `prd-firebase.md` (backend, data, Rules, Functions). Dokumen ini **hanya** mengatur UI/UX dan fitur layar per role.
**Sumber kebutuhan:** Laporan UTS RPL (SRS F-01–F-10, NF-01–NF-06, use case, activity, sequence) dan Desain Sistem (slide 8 antarmuka, slide 9–16 flowchart, prosedur, aturan).
**Konvensi:** **[Usulan]** = rancangan yang tidak ada di dokumen sumber. **[Perlu keputusan]** = tanyakan ke pemilik proyek sebelum dikerjakan.

---

## 0. Cara memakai dokumen ini

Tempel seluruh dokumen ini ke agen pemrograman AI (Claude Code, Cursor, dll.), lalu kerjakan **satu fase per sesi** (bagian 9). Perintah pembuka:

> Baca `prd-ui-ux-per-role.md` dan `prd-firebase.md` sampai habis. Aplikasi sudah berjalan, jadi **jangan membuat ulang proyek**. Kerjakan **Fase U0 (audit)** dulu: laporkan layar apa yang sudah ada, apa yang belum, dan apa yang tidak sesuai PRD ini. Tunggu persetujuan sebelum lanjut ke Fase U1.

## 1. Peran dan aturan kerja untuk agen AI

Kamu adalah senior Flutter engineer sekaligus UI/UX designer. Aturan kerja:

1. **Audit dulu, ubah kemudian.** Aplikasi sudah di-build. Baca kode yang ada (`lib/`, router, tema, repository, `functions/`, `firestore.rules`), pakai ulang apa yang sudah benar, dan ubah seminimal mungkin. Jangan menulis ulang fitur yang sudah lolos.
2. **Jangan mengubah logika server** (Cloud Functions, Security Rules, model data) kecuali sebuah layar mustahil dibuat tanpanya. Jika perlu, catat di `docs/ASSUMPTIONS.md` dan laporkan sebelum mengubah.
3. **Semua validasi absensi tetap di server.** UI hanya menampilkan hasil dan pesan error dari Functions. Klien tidak menulis langsung ke `absensi` dan `sesi_absensi`.
4. Satu **design system** (bagian 2) dipakai di semua layar. Jangan membuat gaya baru per layar.
5. Teks berbahasa Indonesia, kalimat sederhana, tombol berupa kata kerja. Pesan error menyebut apa yang salah dan cara memperbaikinya.
6. Setiap layar wajib punya empat keadaan: **loading** (skeleton), **kosong** (dengan arahan tindakan), **error** (dengan tombol "Coba lagi"), dan **berhasil/terisi**.
7. Waktu tampil dalam WIB (Asia/Jakarta), format Indonesia (mis. "Senin, 30 Nov 2026, 07.15 WIB").
8. Query Firestore dibatasi filter + paginasi; jangan memuat seluruh koleksi ke layar.
9. Jangan menyalin logo, aset, atau teks merek aplikasi lain. Acuan Edlink hanya untuk prinsip tata letak (bersih, mudah dipahami).
10. Setiap fase harus bisa dijalankan (`flutter run -d chrome` dan di ponsel/emulator) dan `flutter analyze` bersih sebelum dianggap selesai.
11. Bila dokumen ini ambigu, pilih opsi paling sederhana, catat asumsi di `docs/ASSUMPTIONS.md`, lalu lanjut.

## 2. Design system

### 2.1 Warna
Laporan (Desain Sistem slide 8) menetapkan **dominasi putih dan biru**. Ini menggantikan hijau `#1A7F37` yang tertulis di `prd-firebase.md` bagian 13. Jika tema di kode masih hijau, ubah ke biru.

| Peran warna | Nilai [Usulan] | Dipakai untuk |
|---|---|---|
| Primer (biru) | `#1565C0` | Tombol utama, menu aktif, tautan, elemen penting |
| Primer gelap | `#0D47A1` | Tekan/hover tombol, header |
| Primer muda | `#E3F2FD` | Latar item terpilih, chip, banner info |
| Latar | `#FFFFFF` / `#F5F7FA` | Halaman / permukaan kartu |
| Teks | `#1F2933` utama, `#52606D` sekunder | |

**Warna status** (wajib sama di seluruh aplikasi; selalu sertakan label teks dan ikon, jangan hanya warna):

| Status | Warna | Ikon [Usulan] |
|---|---|---|
| Hadir | Hijau `#2E7D32` | check_circle |
| Terlambat | Kuning/oranye `#F9A825` | schedule |
| Izin | Biru muda `#4FC3F7` | assignment_late / mail |
| Sakit | Ungu `#7E57C2` | healing |
| Alpa | Merah `#D32F2F` | cancel |

Pastikan kontras teks pada latar status minimal 4.5:1 (pakai teks gelap di atas kuning/biru muda).

### 2.2 Tipografi, jarak, bentuk [Usulan]
- Font: Inter atau Poppins (pakai paket `google_fonts` hanya jika diizinkan; kalau tidak, font bawaan). Skala: judul layar 22/24, judul kartu 16, isi 14, keterangan 12.
- Grid jarak 4/8 px. Sudut kartu 12 px, tombol 10 px. Bayangan tipis atau garis 1 px `#E4E7EB`.
- Target sentuh minimal 48×48 px. Fokus keyboard terlihat jelas di web.

### 2.3 Komponen bersama (buat sekali di `lib/core/widgets/`)
`StatusChip` (label + ikon + warna), `StatCard` (angka besar + label + ikon), `SectionHeader`, `EmptyState` (ilustrasi sederhana + teks + tombol aksi), `ErrorState`, `SkeletonList`, `AppDataTable` (web: tabel dengan sortir/paginasi; mobile: berubah menjadi daftar kartu), `FilterBar` (rentang tanggal, kelas, mapel, status), `ConfirmDialog`, `AppSnackbar` (sukses/error), `PersentaseBar` (bar kehadiran berwarna), `QrDisplay`, `AvatarInisial`.

### 2.4 Responsif dan navigasi
- **≥ 800 px:** sidebar (`NavigationRail`/drawer tetap) + area konten maksimum 1200 px.
- **< 800 px:** `NavigationBar` bawah (maks. 5 item) + `AppBar` atas.
- Menu per role (laporan menyebut menu utama: Login, Dashboard, Scan QR, Rekap, Notifikasi, Profil):

| Role | Menu |
|---|---|
| Admin | Beranda · Data Master · Rekap · Notifikasi · Profil |
| Guru | Beranda · Buat QR · Rekap · Notifikasi · Profil |
| Siswa | Beranda · Scan QR · Riwayat · Notifikasi · Profil |
| Kepala Sekolah | Beranda · Rekap · Notifikasi · Profil |

Ikon lonceng notifikasi dengan badge angka juga tampil di `AppBar`. Di web, Data Master punya submenu: Siswa, Guru, Kelas, Mata Pelajaran, Jadwal, Akun.

## 3. Layar bersama semua role

### 3.1 Login (FR-01, Desain slide 9)
- Layar lebar: dua kolom (kiri panel putih-biru dengan nama sekolah dan satu kalimat tentang absensi QR; kanan form). Layar sempit: hanya form.
- Kolom: **Username**, **Kata sandi** (tombol lihat/sembunyi), tombol biru **Masuk**. Pesan error di bawah kolom: "Username atau kata sandi salah. Periksa lagi atau hubungi admin."
- Flowchart di laporan menyebut pengguna *memilih role* setelah mengisi username dan password. **[Usulan]** Role **dibaca otomatis** dari custom claim (lebih aman dan lebih sedikit langkah). **[Perlu keputusan]** Jika dosen/sekolah ingin pemilih role tampil sesuai flowchart, tampilkan sebagai chip role yang **divalidasi server**: jika role yang dipilih ≠ role akun, tolak dengan pesan "Akun ini bukan akun Guru".
- Akun `nonaktif`: pesan "Akun Anda dinonaktifkan. Hubungi admin sekolah."
- Tidak ada tombol daftar mandiri dan tidak ada login Google (di luar lingkup). Beri teks bantuan "Lupa kata sandi? Hubungi admin."
- Setelah berhasil: arahkan ke Beranda sesuai role. Tombol *Masuk* menampilkan indikator loading dan dinonaktifkan selama proses.

### 3.2 Notifikasi (Siswa/Guru/Admin/Kepsek; F pada use case Siswa)
- Daftar kronologis, belum dibaca ditandai titik biru dan latar `#E3F2FD`. Ketuk = tandai dibaca (hanya field `dibaca` yang boleh diubah klien). Tombol "Tandai semua dibaca".
- Isi contoh per role [Usulan]: Siswa — "Absensi Matematika berhasil dicatat: Hadir", "Anda dicatat Alpa pada Fisika 30 Nov"; Guru — "Sesi Biologi XI-A ditutup otomatis"; Admin — "Akun baru dibuat"; Kepsek — tidak wajib ada.
- Keadaan kosong: "Belum ada notifikasi."

### 3.3 Profil (FR-19)
- Kartu: avatar inisial, nama, role (chip), username, status akun. Data khusus role: Siswa (NISN, kelas), Guru (NIP, kelas yang diwalikan jika ada).
- Aksi: **Ganti kata sandi** (kata sandi lama + baru + konfirmasi; aturan minimal 8 karakter dengan petunjuk langsung), **Keluar** (dengan konfirmasi). Data profil dasar hanya-baca; perubahan data dilakukan Admin.

## 4. Role: ADMIN (platform utama Web)

**Tujuan:** menjaga data master tetap mutakhir dan konsisten, memantau rekap, mengekspor laporan. Sumber: use case Admin; Desain slide 10, 14, 16.

### 4.1 Beranda Admin
- Baris `StatCard`: Total siswa, Total guru, Total kelas, Sesi aktif sekarang, Kehadiran hari ini (%).
- Kartu "Kehadiran hari ini per kelas" (bar horizontal berwarna status) memakai `fl_chart`.
- Kartu "Perlu perhatian" [Usulan]: kelas tanpa jadwal, guru tanpa jadwal, akun nonaktif baru, sesi yang ditutup otomatis hari ini.
- Pintasan: Tambah siswa, Susun jadwal, Buka rekap.

### 4.2 Data Master (FR-03, FR-04, FR-05, FR-06; SRS F-01, F-02)
Pola sama untuk tiap entitas: **daftar + pencarian + filter + tombol "Tambah"** → form dalam dialog/halaman → validasi → simpan.

| Layar | Kolom daftar | Form | Catatan |
|---|---|---|---|
| **Siswa** | NISN, Nama, Kelas, Jenis kelamin, Status akun | NISN, NIS (opsional), nama, jenis kelamin, alamat, kelas, nama orang tua, no. HP orang tua | Cari dengan NISN/nama; filter kelas. Detail siswa menampilkan ringkasan kehadiran pribadi. Impor Excel **[Usulan]** untuk data awal. |
| **Guru** | NIP, Nama, No. HP, Wali kelas | NIP, nama, no. HP, wali kelas (pilih kelas, opsional) | Wali kelas = atribut guru, bukan role terpisah. |
| **Kelas** | Nama kelas, Jurusan, Tingkat, Wali kelas, Jumlah siswa | Nama, jurusan, tingkat | Hapus kelas yang masih berisi siswa → ditolak dengan alasan. |
| **Mata Pelajaran** | Nama mapel | Nama mapel | |
| **Jadwal** | Hari, Jam, Kelas, Mapel, Guru | Kelas + mapel + guru + hari + jam mulai/selesai | Tampilan ganda: tabel dan **kisi mingguan** per kelas. Cegah bentrok (guru atau kelas di jam sama) dengan pesan jelas. |
| **Akun** | Username, Nama, Role, Status | Username, role, tautan ke profil siswa/guru, kata sandi awal | Memanggil `buatAkun`. Aksi per baris: **Reset kata sandi**, **Aktifkan/Nonaktifkan** (dengan konfirmasi). Tampilkan kata sandi awal sekali saja setelah dibuat, dengan tombol salin. |

Kualitas bersama: hapus selalu lewat `ConfirmDialog` dan menyebut dampaknya; formulir menandai kolom wajib; kesalahan validasi tampil di bawah kolom; setelah simpan tampil snackbar sukses dan daftar ter-refresh.

### 4.3 Rekap dan Laporan (FR-15–FR-17; SRS F-05–F-09; Desain slide 13)
Lihat bagian 8 (modul Rekap bersama). Hak Admin: **semua kelas, semua mapel**.
Tambahan Admin: input/ubah **Izin/Sakit** pada catatan yang belum dikunci (FR-13) lewat dialog "Ubah status" (pilih Izin/Sakit, keterangan wajib).

### 4.4 Kriteria terima Admin
- Admin menambah siswa, guru, kelas, mapel, jadwal, dan akun tanpa error, dan data muncul di daftar.
- Pencarian siswa dengan NISN/nama bekerja; bentrok jadwal ditolak dengan pesan jelas.
- Akun nonaktif tidak bisa login; reset kata sandi menghasilkan kata sandi sementara yang bisa disalin.
- Admin bisa membuka rekap semua kelas dan mengekspor PDF/Excel.

## 5. Role: GURU (platform utama Mobile; web boleh)

**Tujuan:** membuka sesi absensi cepat di awal jam pelajaran, memantau siapa yang sudah absen, menutup sesi, melihat rekap kelas yang diajar. Sumber: use case Guru; Desain slide 11, 15, 16; sequence "Guru membuat QR".

### 5.1 Beranda Guru (FR-07)
- Sapaan + tanggal (WIB).
- **Jadwal mengajar hari ini** sebagai daftar kartu: jam, mapel, kelas, status sesi (Belum dibuka / Aktif / Selesai). Kartu yang sedang berlangsung diberi sorotan biru dan tombol besar **Buat QR absensi** (atau **Lanjutkan sesi** bila sudah aktif).
- Jika tidak ada jadwal: "Tidak ada jadwal mengajar hari ini."
- Kartu ringkas "Kehadiran sesi terakhir" (Hadir/Terlambat/Izin/Sakit/Alpa dalam `StatusChip`).
- Bila guru adalah wali kelas: kartu pintasan "Rekap kelas wali".

### 5.2 Buat QR (FR-08; Desain slide 11)
**Langkah 1 — Atur sesi** (form satu layar):
- Pilih **jadwal** (daftar jadwal guru hari ini; bawaan: yang sedang berlangsung). Kelas, mapel, tanggal, dan jam pertemuan terisi otomatis dari jadwal dan tampil hanya-baca.
- **Durasi QR:** chip 5 / 10 / 15 / 30 menit (bawaan 10 menit, **[Perlu keputusan]**).
- **Batas tepat waktu:** pilihan 5 / 10 / 15 menit setelah sesi dibuka (bawaan 15 menit, **[Perlu keputusan]**). Teks bantuan: "Siswa yang scan setelah batas ini dicatat Terlambat."
- Tombol biru **Buat QR absensi** → memanggil `buatSesi`. Error server (jadwal bukan milik guru / di luar jam) ditampilkan jelas.

**Langkah 2 — Layar QR aktif** (layar terpenting aplikasi):
- QR **besar** di tengah (`qr_flutter`), kontras tinggi, bingkai putih. Mode **layar penuh** untuk diproyeksikan ke kelas (tombol "Tampilkan layar penuh"; di web cocok untuk proyektor).
- Di atasnya: mapel, kelas, jam. Di bawah QR: **hitung mundur** sisa durasi (besar), progres melingkar/linear, dan tombol **Tambah waktu** [Usulan, hanya jika didukung server].
- Panel **Daftar hadir langsung** (FR-09): ringkasan `Hadir 24 · Terlambat 2 · Belum 4` dan daftar siswa dengan status real time (stream Firestore). Siswa yang belum absen berada di atas, dengan tombol aksi cepat **Izin** / **Sakit** (membuka dialog keterangan → `inputIzinSakit`).
- Tombol merah/outline **Tutup sesi** → `ConfirmDialog`: "Tutup sesi? 4 siswa yang belum absen akan dicatat Alpa dan data tidak bisa diubah lagi." Setelah sukses → layar **Ringkasan sesi** (jumlah per status, daftar Alpa, tombol "Lihat rekap" dan "Selesai").
- Bila QR kedaluwarsa tetapi sesi belum ditutup: tampil "QR telah berakhir" + tombol Tutup sesi.
- **[Usulan] QR berputar** (jika Fase 6 backend dikerjakan): QR menyegarkan diri tiap ~30 detik dengan animasi halus; UI tidak boleh berkedip saat berganti.
- Layar tidak boleh mati selama QR aktif (`wakelock_plus` **[Usulan]**).

### 5.3 Rekap kelas yang diajar (FR-15–FR-17)
Modul Rekap bersama (bagian 8), dibatasi pada **kelas/mapel yang ia ampu** (BR-8). Guru wali kelas juga melihat **seluruh mapel di kelas walinya**. Guru dapat mengubah status ke Izin/Sakit pada sesi yang belum dikunci dari detail sesi.

### 5.4 Kriteria terima Guru
- Dari Beranda, guru membuat sesi dalam ≤ 3 ketukan dan QR tampil.
- Daftar hadir langsung ter-update tanpa refresh ketika siswa scan.
- Tutup sesi menghasilkan Alpa untuk yang belum scan dan mengunci data; guru lupa menutup → sesi tertutup otomatis dan muncul di notifikasi.
- Guru A tidak bisa membuka rekap kelas yang diampu guru B.

## 6. Role: SISWA (platform utama Mobile)

**Tujuan:** absen secepat mungkin, melihat status dan riwayat sendiri. Sumber: use case Siswa; Desain slide 12, 15, 16; sequence "Siswa melakukan absensi".

### 6.1 Beranda Siswa
- Sapaan, nama kelas.
- **Kartu "Absen sekarang"** besar: muncul bila ada sesi aktif di kelasnya (mapel, guru, sisa waktu) dengan tombol **Scan QR**. Bila tidak ada: "Belum ada sesi absensi yang dibuka."
- **Jadwal hari ini** (daftar jam, mapel, guru) + akses "Lihat jadwal mingguan".
- **Ringkasan kehadiran bulan ini:** `PersentaseBar` (% hadir) + empat angka status.
- Bagian "Aktivitas terbaru": 3 absensi terakhir dengan `StatusChip`.

### 6.2 Scan QR (FR-10, FR-11, FR-12)
Alur sesuai flowchart slide 12:
1. **Layar kamera** (`mobile_scanner`): kamera penuh, bingkai pemindai di tengah, teks "Arahkan kamera ke QR yang ditampilkan guru", tombol senter dan tombol kembali. Minta izin kamera dengan penjelasan satu kalimat sebelum dialog sistem. Bila izin ditolak: layar bantuan berisi langkah mengaktifkannya (khusus web: pastikan HTTPS dan izinkan kamera di browser).
2. QR terbaca → indikator "Memeriksa…" → `validasiQr`.
3. **Layar konfirmasi** (QR valid): kartu detail — **Mata pelajaran, Kelas, Guru, Tanggal & jam**, plus status yang *akan* dicatat ("Hadir" atau "Terlambat") dalam `StatusChip`. Tombol biru **Konfirmasi kehadiran** dan tombol sekunder **Batal**. Tombol dinonaktifkan sambil memproses (cegah ketukan ganda).
4. **Layar hasil:** sukses (ikon centang besar, "Absensi berhasil: Hadir pukul 07.12 WIB", tombol "Lihat riwayat" / "Selesai") atau gagal.
5. **Pesan penolakan** (FR-11), tiap kasus satu layar/kartu dengan tombol jelas:

| Kasus | Pesan | Aksi |
|---|---|---|
| QR kedaluwarsa | "QR sudah berakhir. Minta guru membuka sesi baru." | Scan ulang |
| Bukan kelasnya | "QR ini untuk kelas lain." | Kembali |
| Sudah absen | "Anda sudah absen di sesi ini (Hadir 07.12)." | Lihat riwayat |
| QR tidak dikenal/rusak | "QR tidak valid. Pastikan memindai QR dari guru." | Scan ulang |
| Di luar jadwal | "Absensi hanya bisa dilakukan saat jam pelajaran." | Kembali |
| Jaringan gagal | "Tidak ada koneksi. Periksa internet lalu coba lagi." | Coba lagi |

### 6.3 Jadwal (SRS use case "melihat jadwal")
Tampilan mingguan per hari (tab Senin–Sabtu); hari ini dipilih otomatis. Hanya-baca.

### 6.4 Riwayat kehadiran (FR-14)
- Atas: filter bulan + ringkasan (% hadir, jumlah per status).
- Daftar: tanggal, mapel, jam absen, `StatusChip`; ketuk untuk detail (guru, keterangan bila Izin/Sakit).
- Filter status dan mapel. Keadaan kosong: "Belum ada riwayat kehadiran."
- Siswa **tidak bisa mengubah** data (BR-7); tidak ada tombol edit.

### 6.5 Kriteria terima Siswa
- Dari Beranda ke status "Hadir" dalam ≤ 3 layar (Scan → Konfirmasi → Hasil).
- Semua enam kasus penolakan menampilkan pesan yang sesuai, tanpa catatan ganda.
- Siswa hanya melihat data miliknya; tidak ada akses ke data siswa lain.

## 7. Role: KEPALA SEKOLAH (Web/Mobile, hanya-baca)

**Tujuan:** memantau kedisiplinan dan mengambil keputusan dari data kehadiran. Sumber: use case Kepala Sekolah; Desain slide 14, 16 ("melihat laporan dan statistik kehadiran").

### 7.1 Beranda Kepala Sekolah (dashboard statistik)
- `StatCard`: % kehadiran hari ini, % kehadiran bulan ini, jumlah siswa Alpa hari ini, sesi berjalan.
- **Grafik tren kehadiran** (garis, 30 hari/semester) dan **perbandingan antar kelas** (bar).
- **Distribusi status** (donat/bar: Hadir, Terlambat, Izin, Sakit, Alpa).
- **Kelompok tingkat kehadiran** (FR-16 / F-07): daftar siswa menurut kategori, mis. ≥ 90% *Baik*, 75–89% *Perlu perhatian*, < 75% *Rawan* (ambang **[Perlu keputusan]**), dengan filter kelas. Ketuk nama untuk detail.
- Seluruh dashboard **hanya-baca**: tidak ada tombol ubah/hapus.

### 7.2 Rekap dan Laporan
Modul Rekap bersama (bagian 8) dengan akses **semua kelas**. Tambahan: tampilan **Laporan rapor** (F-08) siap cetak dengan kolom tanda tangan wali kelas dan kepala sekolah.

### 7.3 Kriteria terima Kepala Sekolah
- Melihat statistik semua kelas, tanpa kemampuan mengubah data.
- Mengekspor laporan PDF/Excel dengan isi sama seperti di layar.

## 8. Modul Rekap bersama (Admin · Guru · Kepsek; Desain slide 13)

Satu fitur, hak akses berbeda (BR-8): Admin/Kepsek semua kelas; Guru kelas ajar (+ kelas wali); Siswa tidak memakai modul ini (memakai Riwayat).

**Alur:** buka Rekap → pilih **periode** → pilih **kelas/mapel** → pilih **status** → lihat hasil → (opsional) **Ekspor**.

- **FilterBar:** rentang waktu (preset: Hari ini, Minggu ini, Bulan ini, Semester ini, Tahun ajaran, Kustom), kelas, mapel, status (multi-pilih). **Admin** boleh memilih pengelompokan *harian/mingguan/bulanan* (flowchart Admin slide 10); **semua** role mendapat harian, bulanan, semester, dan **tahunan** (SRS F-05). Filter yang diterapkan tampil sebagai chip.
- **Hasil — 3 tab:**
  1. **Per siswa:** Nama, NISN, jumlah H/T/I/S/A, **% kehadiran** (`PersentaseBar`), kelompok kehadiran. Sortir per kolom.
  2. **Per sesi/tanggal:** tanggal, mapel, guru, ringkasan status. Ketuk → detail sesi (daftar siswa + status).
  3. **Statistik:** grafik ringkas (`fl_chart`).
- **Rumus [Usulan]:** % kehadiran = (Hadir + Terlambat) ÷ (total sesi − sesi dengan Izin/Sakit yang dikecualikan?) — **[Perlu keputusan]** apakah Izin/Sakit dihitung hadir, dikecualikan, atau dihitung tidak hadir. Tulis rumus yang dipilih di bawah tabel agar transparan.
- **Ekspor (FR-17, F-09):** tombol **Ekspor** → pilih **PDF** atau **Excel**.
  - PDF: kop sekolah, periode, kelas, tabel, ringkasan, **kolom tanda tangan Wali Kelas dan Kepala Sekolah**, tanggal cetak.
  - Excel: satu sheet per kelas/periode, header jelas, angka sebagai angka (bukan teks).
  - Isi file **harus sama** dengan yang tampil di layar. Di mobile gunakan `share_plus`; di web unduh langsung.
  - Tampilkan progres saat membuat file dan pesan jika data terlalu besar (sarankan persempit filter).
- **Laporan rapor (F-08):** pratinjau per siswa (data kehadiran semester) siap cetak. **[Perlu keputusan]** format resmi dari sekolah.
- Layar sempit: tabel menjadi daftar kartu; ekspor tetap tersedia.

## 9. Fase pengerjaan UI dan Definition of Done

| Fase | Isi | Definition of Done |
|---|---|---|
| **U0. Audit** | Petakan layar/route/komponen yang sudah ada vs PRD ini; daftar celah; usulan urutan kerja | Laporan audit tertulis di `docs/UI_AUDIT.md`; tidak ada perubahan kode |
| **U1. Design system & shell** | Tema biru, komponen bersama (2.3), navigasi responsif per role, guard rute, Login, Profil, Notifikasi | Empat role login dan melihat menu masing-masing; tampilan konsisten di ≥ 800 px dan < 800 px |
| **U2. Admin** | Beranda, Data Master (siswa, guru, kelas, mapel, jadwal, akun) | Semua CRUD jalan; pencarian; bentrok jadwal ditolak; reset sandi/nonaktif akun jalan |
| **U3. Guru** | Beranda, Buat QR, QR aktif + daftar hadir langsung, tutup sesi, Izin/Sakit | Skenario guru (5.4) lolos |
| **U4. Siswa** | Beranda, Scan QR + konfirmasi + 6 pesan penolakan, Jadwal, Riwayat | Skenario siswa (6.5) lolos |
| **U5. Rekap & Kepsek** | Modul Rekap, ekspor PDF/Excel, dashboard Kepsek, kelompok kehadiran, rapor | Isi ekspor = layar; role dibatasi sesuai BR-8 |
| **U6. Poles** | Skeleton/empty/error di semua layar, aksesibilitas, animasi halus, uji perangkat nyata | Daftar periksa kualitas (bagian 10) lolos |

## 10. Daftar periksa kualitas UI
- [ ] Tidak ada warna yang menjadi satu-satunya penanda status (selalu ada label/ikon).
- [ ] Kontras teks ≥ 4.5:1; target sentuh ≥ 48 px; fokus keyboard terlihat di web.
- [ ] Setiap layar punya loading, kosong, error.
- [ ] Tidak ada teks yang terpotong di lebar 360 px; tidak ada overflow merah Flutter di ukuran apa pun.
- [ ] Tombol aksi menampilkan loading dan tidak bisa ditekan dua kali.
- [ ] Setiap aksi destruktif memakai konfirmasi.
- [ ] Tidak ada panggilan Firestore tanpa filter/batas; daftar panjang dipaginasi.
- [ ] Teks seluruhnya Bahasa Indonesia; waktu dalam WIB.
- [ ] Layar QR guru terbaca dari jarak ±5 m saat layar penuh (uji di proyektor/TV bila ada).

## 11. Skenario uji penerimaan UI

| # | Skenario | Hasil yang diharapkan |
|---|---|---|
| 1 | Login keempat role | Masing-masing masuk ke Beranda dan menu sesuai 2.4 |
| 2 | Login dengan sandi salah / akun nonaktif | Pesan jelas, tanpa membocorkan detail |
| 3 | Admin menambah siswa lalu mencari NISN | Muncul di daftar dan hasil pencarian |
| 4 | Admin menyusun jadwal bentrok | Ditolak dengan pesan yang menyebut bentroknya |
| 5 | Guru membuat sesi 10 menit | QR tampil, hitung mundur jalan, daftar hadir kosong |
| 6 | Siswa kelas benar scan lalu konfirmasi | Hasil "Hadir"; daftar hadir guru ter-update real time |
| 7 | Siswa scan setelah batas tepat waktu | Konfirmasi menampilkan "Terlambat" |
| 8 | Siswa scan QR kedaluwarsa / kelas lain / dua kali | Tiga pesan berbeda sesuai 6.2, tanpa catatan ganda |
| 9 | Guru tutup sesi | Ringkasan sesi; yang belum scan = Alpa |
| 10 | Guru input Izin/Sakit sebelum dikunci | Tercatat; setelah dikunci tombolnya tidak tersedia |
| 11 | Guru A membuka rekap kelas guru B | Tidak tersedia di filter / ditolak |
| 12 | Kepsek membuka dashboard | Hanya-baca; statistik semua kelas |
| 13 | Ekspor PDF dan Excel dari rekap | Isi sama dengan layar; PDF ada kolom tanda tangan |
| 14 | Izin kamera ditolak (web & Android) | Layar bantuan, bukan layar kosong |
| 15 | Ukuran layar 360 px dan 1366 px | Tata letak benar, tidak ada overflow |

## 12. Matriks fitur per role

| Fitur | Admin | Guru | Siswa | Kepsek |
|---|:--:|:--:|:--:|:--:|
| Login/Logout, Profil, Ganti sandi | ✔ | ✔ | ✔ | ✔ |
| Notifikasi | ✔ | ✔ | ✔ | ✔ |
| Kelola siswa/guru/kelas/mapel/jadwal | ✔ | — | — | — |
| Kelola akun (buat, reset, nonaktif) | ✔ | — | — | — |
| Lihat jadwal | ✔ (semua) | ✔ (miliknya) | ✔ (kelasnya) | — |
| Buat QR & tutup sesi | — | ✔ | — | — |
| Daftar hadir langsung | — | ✔ | — | — |
| Scan QR & konfirmasi | — | — | ✔ | — |
| Input Izin/Sakit | ✔ | ✔ | — | — |
| Riwayat/status kehadiran sendiri | — | — | ✔ | — |
| Rekap + persentase + kelompok | ✔ semua | ✔ kelas ajar/wali | — | ✔ semua |
| Ekspor PDF/Excel + rapor | ✔ | ✔ (kelasnya) | — | ✔ |
| Dashboard statistik | ✔ (operasional) | ✔ (ringkas) | ✔ (pribadi) | ✔ (utama) |

## 13. Pemetaan ke SRS dan celah yang ditutup dokumen ini

| SRS | Layar | Catatan |
|---|---|---|
| F-01, F-02 | 4.2 Siswa | CRUD, pencarian, NISN/NIS, kelas, alamat, data orang tua |
| F-03, F-04 | 5.2, 6.2 | Status + guru, mapel, tanggal, jam tercatat otomatis |
| F-05 | 8 | **Tahunan** dan **mingguan** ditambahkan (PRD backend sebelumnya hanya harian/bulanan/semester) |
| F-06, F-07 | 7.1, 8 | % kehadiran dan kelompok tingkat kehadiran |
| F-08, F-09 | 7.2, 8 | Laporan rapor + kolom tanda tangan |
| F-10 | **[Perlu keputusan]** | *Arsip dokumen pendukung* (mis. foto surat izin/sakit). `prd-firebase.md` belum memuatnya. Usul: lampiran opsional pada Izin/Sakit dengan Firebase Storage (butuh paket Blaze dan Rules Storage), atau cukup kolom `keterangan`. |
| NF-01–NF-06 | 2, 10 | Hak akses, antarmuka mudah, cepat, ekspor/backup |
| Notifikasi (use case Siswa) | 3.2 | Menu Notifikasi ditambahkan untuk semua role sesuai Desain slide 8 |

## 14. Pertanyaan terbuka
1. Warna identitas: **biru** (sesuai laporan) — konfirmasi hex-nya, atau pakai `#1565C0`?
2. Login: role dipilih pengguna (sesuai flowchart) atau dibaca otomatis dari akun?
3. Default durasi QR dan batas "Terlambat"?
4. Izin/Sakit dihitung apa dalam % kehadiran?
5. Ambang kelompok kehadiran (Baik / Perlu perhatian / Rawan)?
6. Apakah perlu lampiran dokumen pendukung (F-10)? Jika ya, simpan di Firebase Storage?
7. Apakah Wali Kelas perlu menu khusus, atau cukup akses rekap kelas wali di menu Rekap Guru?
8. Format laporan rapor dan kop/tanda tangan resmi dari sekolah?
9. Apakah QR berputar dikerjakan di versi ini?

## 15. Lampiran: sumber

| Bagian PRD ini | Sumber |
|---|---|
| Warna, status, menu utama | Desain Sistem slide 8 |
| Alur Login | Slide 9, 14 |
| Alur dan layar Admin | Slide 10, 14; Laporan 3.2.4; SRS F-01, F-02, F-05 |
| Alur dan layar Guru | Slide 11, 15; Laporan 3.2.5–3.2.6 |
| Alur dan layar Siswa | Slide 12, 15; Laporan 3.2.6 |
| Modul Rekap & ekspor | Slide 13; SRS F-05–F-09 |
| Hak akses dan aturan absensi | Slide 16 (BR-1–BR-8) |
| Peran Wali Kelas | Laporan 3.1.2 |
