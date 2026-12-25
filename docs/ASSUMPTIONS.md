# Asumsi implementasi

## Migrasi Supabase (Desember 2026)

Versi Firebase lama, termasuk kode dan catatannya, ada di riwayat Git, commit `c487b9f`.

- Aplikasi tidak membaca atau menulis tabel langsung. Semua lewat fungsi SQL yang memeriksa peran, status akun, dan cakupan kelas.
- Daftar hadir diperbarui tiap 5 detik. Status akun dan jumlah notifikasi diperiksa tiap 45 detik. Cara ini menghindari batas koneksi realtime paket gratis.
- Notifikasi dalam aplikasi tetap ada. Push ke perangkat dilepas pada versi ini.
- Beranda dihitung di database. Rekap rinci dibatasi 60.000 catatan per permintaan. Di atas itu, aplikasi menampilkan jumlah per siswa yang dihitung di database.
- PDF rekap berisi jumlah dan persentase per siswa, satu bagian per kelas. Rincian per catatan ada di Excel. Kolom tanda tangan memakai nama wali kelas dan akun kepala sekolah aktif yang terbaru.
- Sesi kedaluwarsa ditutup tiap 2 menit oleh `pg_cron`, dan saat daftar sesi dibuka.
- Absensi pada sesi yang sudah ditutup dapat dikoreksi: admin kapan saja, guru pemilik sesi hingga 7 hari. Ini mengganti aturan PRD yang menolak semua perubahan setelah dikunci. Alasan wajib diisi, siswa diberi tahu bila status berubah, dan riwayatnya tersimpan di `private.koreksi_absensi`.
- Daftar hadir sesi yang sudah ditutup memakai siswa yang tercatat saat itu, jadi tidak berubah ketika siswa pindah kelas.
- Siswa berstatus aktif, lulus, atau pindah/keluar. Siswa yang tidak aktif hilang dari absensi baru dan jumlah siswa, tetapi riwayat dan rekapnya tetap ada. Akunnya masih bisa melihat riwayat dan tidak bisa memindai QR.
- Naik kelas (**Data Master > Siswa > Naik kelas**) memproses semua kelas dalam satu transaksi. Siswa tinggal kelas dikecualikan satu per satu. Wali kelas dan jadwal tidak ikut berubah, dan proses ditolak selama ada sesi berjalan di kelas terkait.
- Rekap lama tetap memakai kelas saat sesi berlangsung, bukan kelas siswa sekarang.
- Impor Excel menerima hingga 500 siswa. Kolom `id_kelas` boleh berisi nama kelas. NISN yang kehilangan angka nol di depan dilengkapi lagi ke 10 angka.
- Akun massal (**Data Master > Akun > Buat akun massal**) memakai NISN atau NIP sebagai username dan kata sandi acak 8 karakter. Kata sandi dibuat di perangkat admin, hanya dapat diunduh dari halaman itu, dan tidak disimpan di server dalam bentuk terbaca.
- Fungsi `kelola-akun` memakai `SUPABASE_SECRET_KEYS` bila tersedia, lalu kunci `service_role` lama sebagai cadangan. Supabase menghentikan kunci lama awal 2027.
- **Beranda > Pantau pelajaran** (admin dan kepala sekolah) membandingkan jadwal dengan sesi absensi hingga 31 hari ke belakang. Tanggal lalu memakai jadwal yang berlaku sekarang, jadi jadwal yang sudah dihapus tidak terhitung. Pada hari libur, jadwal tanpa sesi tidak dianggap terlewat.
- **Absensi susulan** mengisi pelajaran yang terlewat: guru untuk jadwalnya sendiri hingga 7 hari, admin hingga 31 hari. Seluruh siswa aktif di kelas itu harus diisi. Sesinya langsung ditutup, ditandai dengan nama pengisi, dan tidak mencatat jam datang siswa. Daftarnya memakai siswa kelas saat ini. Hari libur dan pelajaran yang belum selesai ditolak. Siswa yang Alpa diberi tahu, dan guru diberi tahu bila admin yang mengisi.
- Jadwal dapat dihapus walau sudah pernah dipakai. Sesi menyimpan kelas, guru, dan mata pelajarannya sendiri, jadi riwayat dan rekap tetap utuh. Untuk ganti semester, gunakan **Data Master > Jadwal > Kosongkan jadwal**. Penghapusan ditolak selama ada sesi yang berjalan dari jadwal itu.
- Impor guru memakai template dari aplikasi. NIP harus berformat Teks, karena Excel mengubah angka yang lebih panjang dari 15 digit. Impor hanya menambah guru baru.
- Jadwal dapat diunduh ke Excel, diubah, lalu diimpor kembali (paling banyak 500 baris). Kolom `kelas`, `mapel`, dan `guru` berisi nama atau ID. Kolom `tanggal` hanya diisi untuk jadwal satu kali. Impor menambah jadwal, tidak mengganti yang lama, dan satu baris yang salah membatalkan semuanya.
- Data Firebase tidak disalin otomatis.
- Proyek Firebase lama `sia-ma-nurul-falah` tidak lagi dipakai aplikasi. Audit sebelumnya menemukan aturannya mengizinkan baca dan tulis tanpa login hingga 29 Desember 2026, jadi tutup atau hapus proyek itu.

## Fase U1

- Warna utama biru `#2F55D4`, dengan font bawaan Flutter. Peran dipilih otomatis dari akun sesudah masuk. Dokumen PRD dan audit lama ada di riwayat Git.
- Beranda tidak mengulang tombol yang sudah ada di menu bawah. Kartu utama guru dan siswa hanya berisi tindakan tersering.
- Tombol **Buat QR** hanya aktif selama jam pelajaran, dengan kelonggaran 5 menit untuk jam perangkat. Server tetap penentunya.
- Login menerima username yang dipetakan ke `@absensi.local`. Akun lama dengan email asli tetap dapat masuk menggunakan alamat email lengkap. Kata sandi diteruskan apa adanya.

## Demo fitur absensi dan rekap

- Satu sesi dapat dibuat per jadwal dan tanggal WIB. Durasi awal QR 10 menit dan batas tepat waktu 5 menit agar Hadir maupun Terlambat dapat didemokan. Sesi juga dibatasi oleh jam selesai jadwal.
- Persentase = (Hadir + Terlambat) ÷ seluruh catatan yang ditampilkan. Izin dan Sakit masuk penyebut. Ambang demo adalah Baik ≥90%, Perlu perhatian ≥75%, dan Rawan <75%.
- QR berputar tiap 5 detik dengan toleransi jaringan hingga 2 detik. Bukti pindai hanya berlaku untuk akun pemindai selama paling lama 30 detik. Perpanjangan maksimal lima menit per tindakan dan dibatasi jam pelajaran serta durasi total 60 menit.
- Lampiran Izin/Sakit disimpan privat di Supabase Storage dan dibuka setelah pemeriksaan peran serta cakupan catatan.
- Rapor demo memakai kop teks dan kolom tanda tangan Wali Kelas serta Kepala Sekolah. Format sekolah dapat ditambahkan ketika tersedia.

## Absensi gerbang

- Siswa memindai QR datang dan QR pulang sekali sehari. Hanya admin yang menampilkan QR. Guru tidak ikut absen gerbang.
- Jam awal: datang 06.00–09.00 dengan batas tepat waktu 07.00, pulang 14.00–15.00, Senin–Sabtu. Admin dapat mengubahnya lewat **Gerbang > Atur jam**.
- QR berganti tiap 5 detik dengan toleransi 2 detik. Pindaian gerbang langsung tercatat tanpa konfirmasi.
- Alpa harian tidak dibuat otomatis supaya hari libur tidak ikut tercatat. Admin menandainya setelah absen datang ditutup.
- Hari libur diatur lewat **Gerbang > Hari libur**. Pada tanggal itu QR gerbang ditutup, sesi pelajaran baru ditolak, dan Alpa harian tidak dapat ditandai. Admin tetap dapat mencatat siswa satu per satu. Alpa gerbang yang telanjur ada hanya dihapus bila admin menyetujuinya. Sesi pelajaran yang sudah ada tidak diubah.
- Izin dan sakit harian mengisi sesi pelajaran hari itu yang masih terbuka atau dibuka kemudian. Pada sesi yang sudah ditutup, hanya Alpa otomatis yang ikut berubah dan perubahannya masuk riwayat koreksi. Alpa yang dicatat guru tetap. Alpa harian tidak memengaruhi absensi pelajaran.
- Izin dan sakit dapat dicatat untuk beberapa hari sekaligus (paling lama 31 hari) dan paling jauh 31 hari ke depan. Hari libur dan hari di luar hari sekolah dilewati. Setelah hari pertama, hari yang siswanya sudah tercatat datang tidak ditimpa. Izin mendatang mengikuti kelas terbaru, dan gugur bila siswa keluar atau tanggalnya dijadikan libur.
- Mengubah atau menghapus izin harian ikut mengubah absensi pelajaran yang berasal dari izin itu. Sesi yang masih berjalan dikosongkan, dan sesi yang sudah ditutup kembali menjadi Alpa otomatis. Pelajaran yang sudah diisi atau dikoreksi langsung tidak ikut berubah.
- Ekspor gerbang sampai 31 hari memuat rincian per hari. Rentang lebih panjang, paling lama satu tahun, hanya memuat jumlah per siswa. Siswa yang pindah kelas mendapat satu baris untuk tiap kelas.
- Beranda admin dan kepala sekolah menampilkan ringkasan gerbang hari ini. Wali kelas melihat gerbang kelasnya sendiri dari beranda, tanpa hak mengubah.

## Tampilan

- Tampilan mengikuti referensi pengguna: kepala biru yang memudar, kartu putih membulat, tombol utama hitam, dan navigasi bawah melayang. Warna dan bentuk diatur di `lib/core/app_theme.dart`.
- Tombol mengecil saat ditekan, dan aplikasi dibuka dengan logo yang membesar dan memudar. Animasi dimatikan bila perangkat meminta gerak dikurangi.
- Tombol kembali Android berpindah ke menu sebelumnya atau beranda. Di beranda dan halaman masuk, aplikasi baru ditutup setelah ditekan dua kali dalam 2 detik.
- Pencarian di beranda hanya untuk admin, dan membuka Data Master > Siswa dengan kata yang diketik.
- Font memakai bawaan Flutter.
- Tidak ada panel lipat. Bagian halaman dipilih lewat tab yang bergeser, dan filter atau daftar tambahan dibuka di lembar bawah.
- Ikon memakai gaya garis satu warna tanpa latar. Warna hanya untuk status kehadiran. Menu bawah memakai ikon penuh saat dipilih.
- Data Master dikelompokkan: Orang, Akademik, Tahun ajaran baru, dan Cadangan. Di tiap daftar, tindakan yang jarang dipakai ada di **Lainnya**.
- Absensi QR: guru memilih pelajaran dengan sekali ketuk, dan daftar sesi berjalan bisa disaring menurut yang belum tercatat. Petak angka di gerbang sekaligus menjadi saringan.
- Rekap: periode cepat (hari ini, minggu, bulan, semester) ada di atas, periode lain di Filter. Jumlah per status ditulis dengan kata, mis. "4 hadir · 1 izin".
- Grafik ada di `lib/features/charts.dart`: tren per tanggal, perbandingan kelas, dan cincin sebaran status.
- Isi halaman memudar masuk, angka menghitung naik, grafik tumbuh, dan hasil pindai menampilkan tanda centang. Semua mati bila gerak dikurangi.
Penyegaran visual memakai frame PNG ekspor Figma yang diberikan pengguna. Logo resmi dipakai di login, header, dan kop PDF. Peran login tetap diperoleh dari akun agar pilihan tampilan tidak mengubah hak akses.
