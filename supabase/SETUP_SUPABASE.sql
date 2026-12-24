-- =====================================================================
-- SIA MA Nurul Falah: skema Supabase
-- Cara pakai: Supabase > SQL Editor > New query > tempel semua isi > Run.
-- Aman dijalankan berulang kali. Data yang sudah ada tidak dihapus.
--
-- Prinsip keamanan:
--   * Semua tabel memakai RLS tanpa policy, jadi tertutup bagi aplikasi.
--   * Aplikasi hanya memanggil fungsi di schema public. Setiap fungsi
--     memeriksa akun aktif, peran, dan cakupan data.
--   * Fungsi pembantu ada di schema private yang tidak dibuka lewat API.
-- =====================================================================

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated, service_role;

-- ---------------------------------------------------------------- Tabel
create table if not exists public.users (
  uid uuid primary key references auth.users(id) on delete cascade,
  username text not null unique,
  nama text not null,
  role text not null check (role in ('admin','guru','siswa','kepala_sekolah')),
  status text not null default 'aktif' check (status in ('aktif','nonaktif')),
  dibuat_pada timestamptz not null default now()
);
create table if not exists public.kelas (
  id text primary key default gen_random_uuid()::text,
  nama_kelas text not null,
  jurusan text not null,
  tingkat text not null
);
create table if not exists public.mata_pelajaran (
  id text primary key default gen_random_uuid()::text,
  nama_mapel text not null
);
create table if not exists public.siswa (
  id text primary key default gen_random_uuid()::text,
  uid uuid unique references public.users(uid) on delete set null,
  nisn text not null unique check (nisn ~ '^[0-9]{10}$'),
  nis text,
  nama_siswa text not null,
  jenis_kelamin text not null check (jenis_kelamin in ('L','P')),
  alamat text,
  id_kelas text not null references public.kelas(id),
  nama_ortu text,
  no_hp_ortu text
);
-- Siswa lulus atau keluar tidak ikut absensi baru, tetapi riwayatnya tetap ada.
alter table public.siswa add column if not exists status_siswa text not null default 'aktif'
  check (status_siswa in ('aktif','lulus','keluar'));
create table if not exists public.guru (
  id text primary key default gen_random_uuid()::text,
  uid uuid unique references public.users(uid) on delete set null,
  nip text not null unique,
  nama_guru text not null,
  no_hp text,
  wali_kelas_id_kelas text references public.kelas(id),
  id_mapel_1 text references public.mata_pelajaran(id),
  id_mapel_2 text references public.mata_pelajaran(id)
);
create table if not exists public.jadwal (
  id text primary key default gen_random_uuid()::text,
  id_kelas text not null references public.kelas(id),
  id_guru text not null references public.guru(id),
  id_mapel text not null references public.mata_pelajaran(id),
  hari smallint not null check (hari between 0 and 6),
  tanggal_jadwal date,
  jam_mulai text not null check (jam_mulai ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
  jam_selesai text not null check (jam_selesai ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
  check (jam_mulai < jam_selesai)
);
create table if not exists public.sesi_absensi (
  id text primary key,
  id_jadwal text references public.jadwal(id),
  id_kelas text not null references public.kelas(id),
  id_guru text not null references public.guru(id),
  id_mapel text not null references public.mata_pelajaran(id),
  tanggal date not null,
  jam_dibuka timestamptz not null,
  batas_tepat_waktu timestamptz not null,
  jam_ditutup timestamptz not null,
  status_sesi text not null default 'aktif' check (status_sesi in ('aktif','ditutup')),
  mode_absensi text not null default 'qr' check (mode_absensi in ('qr','manual')),
  ditutup_pada timestamptz
);
create table if not exists public.absensi (
  id text primary key,
  id_sesi text not null references public.sesi_absensi(id),
  id_siswa text not null references public.siswa(id),
  status_absensi text not null check (status_absensi in ('hadir','terlambat','izin','sakit','alpa')),
  jam_absen timestamptz not null default now(),
  dicatat_oleh text not null check (dicatat_oleh in ('siswa','guru','admin','sistem')),
  keterangan text not null default '',
  dikunci boolean not null default false,
  lampiran_path text unique,
  lampiran_nama text,
  lampiran_tipe text,
  unique (id_sesi, id_siswa)
);
-- Izin yang berasal dari gerbang ikut berubah bila catatan gerbangnya diubah atau dihapus.
-- Nama pengisi bila absensi diisi setelah pelajaran lewat.
alter table public.sesi_absensi add column if not exists susulan_oleh text;
alter table public.absensi add column if not exists dari_gerbang boolean not null default false;
create table if not exists public.notifikasi (
  id uuid primary key default gen_random_uuid(),
  uid_penerima uuid not null references public.users(uid) on delete cascade,
  judul text not null,
  isi text not null,
  dibaca boolean not null default false,
  waktu timestamptz not null default now()
);
-- Token QR dan bukti pindai tidak pernah bisa dibaca aplikasi.
create table if not exists private.sesi_rahasia (
  id_sesi text primary key references public.sesi_absensi(id) on delete cascade,
  token text not null,
  diputar timestamptz not null,
  token_lama text,
  token_lama_sampai timestamptz
);
create table if not exists private.bukti_pindai (
  id_sesi text references public.sesi_absensi(id) on delete cascade,
  id_siswa text references public.siswa(id) on delete cascade,
  token text not null,
  kedaluwarsa timestamptz not null,
  primary key (id_sesi, id_siswa)
);
-- Riwayat perubahan absensi setelah sesi ditutup.
create table if not exists private.koreksi_absensi (
  id bigint generated always as identity primary key,
  id_absensi text not null references public.absensi(id) on delete cascade,
  uid uuid references public.users(uid) on delete set null,
  nama text not null,
  dari text not null,
  ke text not null,
  alasan text not null,
  waktu timestamptz not null default now()
);

create index if not exists siswa_kelas_idx on public.siswa(id_kelas);
create index if not exists guru_wali_idx on public.guru(wali_kelas_id_kelas);
create index if not exists jadwal_guru_idx on public.jadwal(id_guru);
create index if not exists jadwal_kelas_idx on public.jadwal(id_kelas);
create index if not exists jadwal_hari_idx on public.jadwal(hari);
create index if not exists sesi_tanggal_idx on public.sesi_absensi(tanggal, id_kelas);
create index if not exists sesi_guru_idx on public.sesi_absensi(id_guru, tanggal);
create index if not exists sesi_jadwal_idx on public.sesi_absensi(id_jadwal);
create index if not exists sesi_aktif_idx on public.sesi_absensi(jam_ditutup) where status_sesi = 'aktif';
create index if not exists absensi_siswa_idx on public.absensi(id_siswa);
create index if not exists koreksi_absensi_idx on private.koreksi_absensi(id_absensi, id desc);
create index if not exists notifikasi_penerima_idx on public.notifikasi(uid_penerima, waktu desc);
create index if not exists notifikasi_baru_idx on public.notifikasi(uid_penerima) where not dibaca;

do $$
declare t text;
begin
  foreach t in array array['public.users','public.kelas','public.mata_pelajaran','public.siswa','public.guru',
    'public.jadwal','public.sesi_absensi','public.absensi','public.notifikasi',
    'private.sesi_rahasia','private.bukti_pindai','private.koreksi_absensi'] loop
    execute format('alter table %s enable row level security', t);
    execute format('revoke all on table %s from public, anon, authenticated', t);
    execute format('grant all on table %s to service_role', t);
  end loop;
end $$;

-- ------------------------------------------------------ Fungsi pembantu
-- HINT membawa kode error dan DETAIL membawa data tambahan ke aplikasi.
create or replace function private.gagal(kode text, pesan text, rincian jsonb default null)
returns void language plpgsql as $$
begin
  raise exception using errcode = 'P0001', message = pesan, hint = kode, detail = coalesce(rincian::text, '');
end $$;

create or replace function private.ms(t timestamptz) returns bigint
language sql immutable as $$ select floor(extract(epoch from t) * 1000)::bigint $$;

create or replace function private.awal_hari(d date) returns timestamptz
language sql stable as $$ select d::timestamp at time zone 'Asia/Jakarta' $$;

create or replace function private.hari_ini() returns date
language sql stable as $$ select (now() at time zone 'Asia/Jakarta')::date $$;

create or replace function private.acak() returns text
language sql volatile as $$
  select replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '') $$;

create or replace function private.teks(data jsonb, kunci text, label text, wajib boolean default true)
returns text language plpgsql stable set search_path = public, private, pg_temp as $$
declare hasil text := btrim(data ->> kunci);
begin
  if coalesce(jsonb_typeof(data -> kunci), 'null') not in ('string','null')
     or length(hasil) > 240 or (wajib and coalesce(hasil, '') = '') then
    perform private.gagal('invalid-argument', label || ' tidak valid.');
  end if;
  return nullif(hasil, '');
end $$;

create or replace function private.kunci(data jsonb, nama text, wajib boolean default true)
returns text language plpgsql stable set search_path = public, private, pg_temp as $$
declare hasil text := private.teks(data, nama, 'ID', wajib);
begin
  if hasil !~ '^[a-zA-Z0-9_-]{1,128}$' then
    perform private.gagal('invalid-argument', 'ID tidak valid.');
  end if;
  return hasil;
end $$;

-- Tanggal wajib berformat YYYY-MM-DD dan benar-benar ada di kalender.
create or replace function private.tanggal(nilai text, label text)
returns date language plpgsql stable set search_path = public, private, pg_temp as $$
declare hasil date;
begin
  if nilai ~ '^\d{4}-\d{2}-\d{2}$' then
    begin hasil := nilai::date; exception when others then hasil := null; end;
  end if;
  if hasil is null then perform private.gagal('invalid-argument', label || ' tidak valid.'); end if;
  return hasil;
end $$;

-- Memastikan pemanggil masuk, aktif, dan memiliki peran yang diizinkan.
create or replace function private.masuk(variadic peran text[])
returns public.users language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare akun public.users;
begin
  if auth.uid() is null then perform private.gagal('unauthenticated', 'Silakan masuk kembali.'); end if;
  select * into akun from public.users where uid = auth.uid();
  if akun.uid is null or akun.status <> 'aktif' or not (akun.role = any(peran)) then
    perform private.gagal('permission-denied', 'Akun tidak memiliki akses untuk tindakan ini.');
  end if;
  return akun;
end $$;

create or replace function private.siswa_saya(p_uid uuid) returns public.siswa
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare hasil public.siswa;
begin
  select * into hasil from public.siswa where uid = p_uid;
  if hasil.id is null then perform private.gagal('failed-precondition', 'Profil belum terhubung. Hubungi admin.'); end if;
  return hasil;
end $$;

-- Untuk memindai QR. Siswa lulus atau keluar hanya dapat melihat riwayat.
create or replace function private.siswa_aktif(p_uid uuid) returns public.siswa
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare hasil public.siswa := private.siswa_saya(p_uid);
begin
  if hasil.status_siswa <> 'aktif' then
    perform private.gagal('permission-denied', 'Anda tercatat sudah ' || hasil.status_siswa || '. Hubungi admin bila ini keliru.');
  end if;
  return hasil;
end $$;

create or replace function private.guru_saya(p_uid uuid) returns public.guru
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare hasil public.guru;
begin
  select * into hasil from public.guru where uid = p_uid;
  if hasil.id is null then perform private.gagal('failed-precondition', 'Profil belum terhubung. Hubungi admin.'); end if;
  return hasil;
end $$;

create or replace function private.beri_tahu(p_uid uuid, p_judul text, p_isi text) returns void
language sql security definer set search_path = public, private, pg_temp as $$
  insert into public.notifikasi(uid_penerima, judul, isi) select p_uid, p_judul, p_isi where p_uid is not null $$;

create or replace function private.sesi_json(p_id text) returns jsonb
language sql stable security definer set search_path = public, private, pg_temp as $$
  select jsonb_build_object('id', s.id, 'id_jadwal', s.id_jadwal, 'id_kelas', s.id_kelas, 'id_guru', s.id_guru,
    'id_mapel', s.id_mapel, 'uid_guru', g.uid, 'tanggal', private.ms(private.awal_hari(s.tanggal)),
    'jam_dibuka', private.ms(s.jam_dibuka), 'jam_ditutup', private.ms(s.jam_ditutup),
    'batas_tepat_waktu', private.ms(s.batas_tepat_waktu), 'status_sesi', s.status_sesi,
    'mode_absensi', s.mode_absensi, 'susulan', s.susulan_oleh, 'kelas', k.nama_kelas, 'mapel', m.nama_mapel, 'guru', g.nama_guru)
  from public.sesi_absensi s join public.kelas k on k.id = s.id_kelas
    join public.mata_pelajaran m on m.id = s.id_mapel join public.guru g on g.id = s.id_guru
  where s.id = p_id $$;

create or replace function private.jadwal_json(p_guru text, p_kelas text) returns jsonb
language sql stable security definer set search_path = public, private, pg_temp as $$
  select coalesce(jsonb_agg(to_jsonb(j) || jsonb_build_object('kelas', k.nama_kelas, 'mapel', m.nama_mapel,
    'guru', g.nama_guru) order by j.hari, j.jam_mulai), '[]')
  from public.jadwal j join public.kelas k on k.id = j.id_kelas
    join public.mata_pelajaran m on m.id = j.id_mapel join public.guru g on g.id = j.id_guru
  where j.id_guru = p_guru or j.id_kelas = p_kelas $$;

-- Menutup sesi, mencatat Alpa, dan mengunci data dalam satu transaksi.
create or replace function private.tutup_sesi(p_id text, p_uid uuid default null) returns integer
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare sesi public.sesi_absensi; pemilik uuid; jumlah integer;
begin
  select * into sesi from public.sesi_absensi where id = p_id for update;
  select uid into pemilik from public.guru where id = sesi.id_guru;
  if sesi.id is null or (p_uid is not null and pemilik is distinct from p_uid) then
    perform private.gagal('permission-denied', 'Sesi tidak dapat ditutup.');
  end if;
  if sesi.status_sesi = 'ditutup' or (p_uid is null and sesi.jam_ditutup > now()) then return 0; end if;
  perform private.terapkan_izin(p_id);
  with baru as (
    insert into public.absensi(id, id_sesi, id_siswa, status_absensi, dicatat_oleh, dikunci)
    select p_id || '_' || s.id, p_id, s.id, 'alpa', 'sistem', true
    from public.siswa s where s.id_kelas = sesi.id_kelas and s.status_siswa = 'aktif'
    on conflict (id_sesi, id_siswa) do nothing returning id_siswa
  ), kabar as (
    insert into public.notifikasi(uid_penerima, judul, isi)
    select s.uid, 'Anda dicatat Alpa', 'Sesi absensi telah ditutup.'
    from baru join public.siswa s on s.id = baru.id_siswa where s.uid is not null
  )
  select count(*) into jumlah from baru;
  update public.absensi set dikunci = true where id_sesi = p_id and not dikunci;
  update public.sesi_absensi set status_sesi = 'ditutup', ditutup_pada = now() where id = p_id;
  delete from private.sesi_rahasia where id_sesi = p_id;
  delete from private.bukti_pindai where id_sesi = p_id;
  if p_uid is null then
    perform private.beri_tahu(pemilik, 'Sesi ditutup otomatis', 'Waktu sesi absensi telah berakhir.');
  end if;
  return jumlah;
end $$;

create or replace function private.tutup_kedaluwarsa() returns void
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare s record;
begin
  for s in select id from public.sesi_absensi
    where status_sesi = 'aktif' and jam_ditutup <= now() order by jam_ditutup limit 50 loop
    begin
      perform private.tutup_sesi(s.id);
    exception when others then
      raise warning 'Sesi % gagal ditutup: %', s.id, sqlerrm;
    end;
  end loop;
end $$;

-- Dipakai sekali untuk admin pertama. Hanya bisa dijalankan dari SQL Editor.
create or replace function private.jadikan_admin(p_email text, p_nama text) returns text
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun uuid;
begin
  select id into akun from auth.users where lower(email) = lower(p_email);
  if akun is null then raise exception 'Akun % belum ada di Authentication > Users.', p_email; end if;
  insert into public.users(uid, username, nama, role)
  values (akun, split_part(lower(p_email), '@', 1), p_nama, 'admin')
  on conflict (uid) do update set role = 'admin', status = 'aktif', nama = excluded.nama;
  return 'Admin siap: ' || p_email;
end $$;

-- =====================================================================
-- Fungsi yang dipanggil aplikasi
-- =====================================================================
create or replace function public."profilSaya"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare akun public.users; s public.siswa; g public.guru;
begin
  if auth.uid() is null then perform private.gagal('unauthenticated', 'Silakan masuk kembali.'); end if;
  select * into akun from public.users where uid = auth.uid();
  if akun.uid is null then perform private.gagal('not-found', 'Data akun belum lengkap. Hubungi admin sekolah.'); end if;
  if akun.status <> 'aktif' then return jsonb_build_object('status', akun.status); end if;
  select * into s from public.siswa where uid = akun.uid;
  select * into g from public.guru where uid = akun.uid;
  return jsonb_build_object('username', akun.username, 'nama', akun.nama, 'role', akun.role, 'status', akun.status,
    'id_kelas', s.id_kelas, 'wali_kelas_id_kelas', g.wali_kelas_id_kelas, 'nisn', s.nisn, 'nip', g.nip,
    'kelas', (select nama_kelas from public.kelas where id = coalesce(s.id_kelas, g.wali_kelas_id_kelas)),
    'belum_dibaca', (select count(*) from public.notifikasi where uid_penerima = akun.uid and not dibaca));
end $$;

-- ----------------------------------------------------------- Notifikasi
create or replace function public."notifikasiSaya"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin','guru','siswa','kepala_sekolah');
  hal integer := greatest(0, least(1000, coalesce((data ->> 'halaman')::integer, 0)));
begin
  return (
    with ambil as (
      select id, judul, isi, dibaca, private.ms(waktu) as waktu, row_number() over (order by notifikasi.waktu desc, id) as n
      from public.notifikasi where uid_penerima = akun.uid order by notifikasi.waktu desc, id offset hal * 20 limit 21
    )
    select jsonb_build_object('rows', coalesce(jsonb_agg(to_jsonb(a) - 'n' order by n)
      filter (where n <= hal * 20 + 20), '[]'), 'lanjut', count(*) > 20) from ambil a);
end $$;

-- Tanpa id, semua notifikasi pemanggil ditandai dibaca.
create or replace function public."tandaiDibaca"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin','guru','siswa','kepala_sekolah');
begin
  update public.notifikasi set dibaca = true
  where uid_penerima = akun.uid and not dibaca and (data ->> 'id' is null or id::text = data ->> 'id');
  return '{"ok":true}';
end $$;

-- ---------------------------------------------------------- Data master
create or replace function public."dataMaster"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare
  jenis text := data ->> 'jenis';
  cari text := lower(coalesce(private.teks(data, 'cari', 'Pencarian', false), ''));
  kelas_id text := private.kunci(data, 'kelas', false); v_status text := coalesce(data ->> 'status_siswa', 'aktif');
  mulai integer := 0; ukuran integer := 30; kolom text[]; urut text; hasil jsonb; total integer;
begin
  perform private.masuk('admin');
  if coalesce(data ->> 'cursor', '') ~ '^\d{1,7}$' then mulai := (data ->> 'cursor')::integer; end if;
  if coalesce(data ->> 'ukuran', '') ~ '^\d{1,3}$' then
    ukuran := greatest(1, least(500, (data ->> 'ukuran')::integer));
  end if;
  case jenis
    when 'siswa' then kolom := '{nisn,nis,nama_siswa,jenis_kelamin,alamat,nama_ortu,no_hp_ortu}'; urut := 'nama_siswa';
    when 'guru' then kolom := '{nip,nama_guru,no_hp}'; urut := 'nama_guru';
    when 'kelas' then kolom := '{nama_kelas,jurusan,tingkat}'; urut := 'nama_kelas';
    when 'mata_pelajaran' then kolom := '{nama_mapel}'; urut := 'nama_mapel';
    when 'jadwal' then kolom := '{tanggal_jadwal,jam_mulai,jam_selesai,kelas,guru,mapel}'; urut := 'hari, t.jam_mulai';
    when 'users' then kolom := '{username,nama,role,status}'; urut := 'username';
    else perform private.gagal('invalid-argument', 'Jenis data tidak dikenal.');
  end case;
  execute format($q$
    with isi as (
      select to_jsonb(t) %s as baris, row_number() over (order by t.%s, %s) as n
      from public.%I t where ($1 is null or %s) and %s
    ), cocok as (
      select baris, row_number() over (order by n) as n from isi
      where $2 = '' or exists (select 1 from jsonb_each_text(baris) e where e.key = any($3) and strpos(lower(e.value), $2) > 0)
    )
    select count(*), coalesce(jsonb_agg(baris order by n) filter (where n > $4 and n <= $4 + $5), '[]') from cocok $q$,
    case jenis
      when 'siswa' then $x$ || jsonb_build_object('status_akun', coalesce(
        (select u.status from public.users u where u.uid = t.uid), 'Belum terhubung'))$x$
      when 'kelas' then $x$ || jsonb_build_object(
        'wali', coalesce((select min(g.nama_guru) from public.guru g where g.wali_kelas_id_kelas = t.id), '—'),
        'jumlah_siswa', (select count(*) from public.siswa s where s.id_kelas = t.id and s.status_siswa = 'aktif'))$x$
      when 'jadwal' then $x$ || jsonb_build_object(
        'kelas', (select k.nama_kelas from public.kelas k where k.id = t.id_kelas),
        'guru', (select g.nama_guru from public.guru g where g.id = t.id_guru),
        'mapel', (select m.nama_mapel from public.mata_pelajaran m where m.id = t.id_mapel))$x$
      when 'users' then $x$ || jsonb_build_object('id', t.uid)$x$
      else '' end,
    urut, case when jenis = 'users' then 't.uid' else 't.id' end, jenis,
    case when jenis in ('siswa','jadwal') then 't.id_kelas = $1' else 'true' end,
    case when jenis = 'siswa' then $x$($6 = 'semua' or t.status_siswa = $6)$x$ else 'true' end)
  into total, hasil using kelas_id, cari, kolom, mulai, ukuran, v_status;
  return jsonb_build_object('rows', hasil,
    'next', case when total > mulai + ukuran then (mulai + ukuran)::text end);
end $$;

create or replace function public."simpanMaster"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare
  jenis text := data ->> 'jenis';
  n jsonb := coalesce(data -> 'nilai', '{}');
  v_id text := private.kunci(data, 'id', false);
  v_baru boolean := v_id is null;
  lama public.guru; pengajar public.guru; bentrok public.jadwal;
  m1 text; m2 text; v_kelas text; v_guru text; v_mapel text; v_hari text; v_tgl date; v_awal text; v_akhir text;
begin
  perform private.masuk('admin');
  if jsonb_typeof(n) <> 'object' then perform private.gagal('invalid-argument', 'Data tidak valid.'); end if;
  v_id := coalesce(v_id, gen_random_uuid()::text);

  if jenis = 'kelas' then
    insert into public.kelas (id, nama_kelas, jurusan, tingkat)
    select v_id, private.teks(n,'nama_kelas','nama kelas'), private.teks(n,'jurusan','jurusan'), private.teks(n,'tingkat','tingkat')
    where v_baru or exists (select 1 from public.kelas where id = v_id)
    on conflict (id) do update set nama_kelas = excluded.nama_kelas, jurusan = excluded.jurusan, tingkat = excluded.tingkat;

  elsif jenis = 'mata_pelajaran' then
    insert into public.mata_pelajaran (id, nama_mapel)
    select v_id, private.teks(n,'nama_mapel','nama mapel')
    where v_baru or exists (select 1 from public.mata_pelajaran where id = v_id)
    on conflict (id) do update set nama_mapel = excluded.nama_mapel;

  elsif jenis = 'siswa' then
    if private.teks(n,'nisn','NISN') !~ '^\d{10}$' then
      perform private.gagal('invalid-argument', 'NISN harus terdiri dari 10 angka.');
    end if;
    if coalesce(n ->> 'jenis_kelamin', '') not in ('L','P') then
      perform private.gagal('invalid-argument', 'Pilih jenis kelamin L atau P.');
    end if;
    insert into public.siswa (id, nisn, nis, nama_siswa, jenis_kelamin, alamat, id_kelas, nama_ortu, no_hp_ortu)
    select v_id, private.teks(n,'nisn','NISN'), private.teks(n,'nis','NIS',false), private.teks(n,'nama_siswa','nama siswa'),
      n ->> 'jenis_kelamin', private.teks(n,'alamat','alamat',false), private.kunci(n,'id_kelas'),
      private.teks(n,'nama_ortu','nama orang tua',false), private.teks(n,'no_hp_ortu','nomor HP orang tua',false)
    where v_baru or exists (select 1 from public.siswa where id = v_id)
    on conflict (id) do update set nisn = excluded.nisn, nis = excluded.nis, nama_siswa = excluded.nama_siswa,
      jenis_kelamin = excluded.jenis_kelamin, alamat = excluded.alamat, id_kelas = excluded.id_kelas,
      nama_ortu = excluded.nama_ortu, no_hp_ortu = excluded.no_hp_ortu;

  elsif jenis = 'guru' then
    -- Kunci yang sama dipakai saat menyimpan jadwal agar penugasan dan jadwal selalu cocok.
    perform pg_advisory_xact_lock(hashtext('sia_jadwal'));
    select * into lama from public.guru where id = v_id;
    m1 := case when n ? 'id_mapel_1' then private.kunci(n,'id_mapel_1',false) else lama.id_mapel_1 end;
    m2 := case when n ? 'id_mapel_2' then private.kunci(n,'id_mapel_2',false) else lama.id_mapel_2 end;
    if (lama.id is null or m2 is not null or lama.id_mapel_1 is not null) and m1 is null then
      perform private.gagal('invalid-argument', 'Pilih mata pelajaran utama guru.');
    end if;
    if m1 = m2 then perform private.gagal('invalid-argument', 'Mata pelajaran kedua harus berbeda.'); end if;
    if m1 is not null and exists (select 1 from public.jadwal where id_guru = v_id
        and (tanggal_jadwal is null or tanggal_jadwal >= private.hari_ini())
        and id_mapel <> m1 and id_mapel is distinct from m2) then
      perform private.gagal('failed-precondition',
        'Pindahkan jadwal untuk mata pelajaran di luar penugasan guru ini terlebih dahulu.');
    end if;
    insert into public.guru (id, nip, nama_guru, no_hp, wali_kelas_id_kelas, id_mapel_1, id_mapel_2)
    select v_id, private.teks(n,'nip','NIP'), private.teks(n,'nama_guru','nama guru'), private.teks(n,'no_hp','nomor HP',false),
      private.kunci(n,'wali_kelas_id_kelas',false), m1, m2
    where v_baru or lama.id is not null
    on conflict (id) do update set nip = excluded.nip, nama_guru = excluded.nama_guru, no_hp = excluded.no_hp,
      wali_kelas_id_kelas = excluded.wali_kelas_id_kelas, id_mapel_1 = excluded.id_mapel_1, id_mapel_2 = excluded.id_mapel_2;

  elsif jenis = 'jadwal' then
    v_kelas := private.kunci(n,'id_kelas'); v_guru := private.kunci(n,'id_guru'); v_mapel := private.kunci(n,'id_mapel');
    v_awal := private.teks(n,'jam_mulai','jam mulai'); v_akhir := private.teks(n,'jam_selesai','jam selesai');
    v_hari := coalesce(n ->> 'hari', '');
    if coalesce(n ->> 'tanggal_jadwal', '') <> '' then
      v_tgl := private.tanggal(n ->> 'tanggal_jadwal', 'Tanggal jadwal');
      v_hari := extract(dow from v_tgl)::text;
    end if;
    if v_hari !~ (case when v_tgl is null then '^[1-6]$' else '^[0-6]$' end)
       or v_awal !~ '^([01]\d|2[0-3]):[0-5]\d$' or v_akhir !~ '^([01]\d|2[0-3]):[0-5]\d$' or v_awal >= v_akhir then
      perform private.gagal('invalid-argument', 'Pilih hari dan rentang jam yang valid.');
    end if;
    perform pg_advisory_xact_lock(hashtext('sia_jadwal'));
    select * into pengajar from public.guru where id = v_guru;
    if pengajar.id_mapel_1 is not null and v_mapel <> pengajar.id_mapel_1 and v_mapel is distinct from pengajar.id_mapel_2 then
      perform private.gagal('invalid-argument', 'Guru ini tidak mengampu mata pelajaran tersebut.');
    end if;
    select * into bentrok from public.jadwal j where j.hari = v_hari::smallint and j.id <> v_id
      and (j.tanggal_jadwal is null or v_tgl is null or j.tanggal_jadwal = v_tgl)
      and (j.id_guru = v_guru or j.id_kelas = v_kelas) and j.jam_mulai < v_akhir and j.jam_selesai > v_awal limit 1;
    if bentrok.id is not null then
      perform private.gagal('already-exists', 'Jadwal bentrok pada ' || bentrok.jam_mulai || '–' || bentrok.jam_selesai ||
        case when bentrok.id_guru = v_guru then ' untuk guru ini.' else ' untuk kelas ini.' end);
    end if;
    insert into public.jadwal (id, id_kelas, id_guru, id_mapel, hari, tanggal_jadwal, jam_mulai, jam_selesai)
    select v_id, v_kelas, v_guru, v_mapel, v_hari::smallint, v_tgl, v_awal, v_akhir
    where v_baru or exists (select 1 from public.jadwal where id = v_id)
    on conflict (id) do update set id_kelas = excluded.id_kelas, id_guru = excluded.id_guru, id_mapel = excluded.id_mapel,
      hari = excluded.hari, tanggal_jadwal = excluded.tanggal_jadwal, jam_mulai = excluded.jam_mulai, jam_selesai = excluded.jam_selesai;
  else
    perform private.gagal('invalid-argument', 'Jenis data tidak dikenal.');
  end if;
  if not found then perform private.gagal('not-found', 'Data sudah tidak tersedia.'); end if;
  return jsonb_build_object('id', v_id);
exception
  when unique_violation then
    perform private.gagal('already-exists', case jenis when 'siswa' then 'NISN' else 'NIP' end || ' sudah digunakan.');
  when foreign_key_violation then
    perform private.gagal('invalid-argument', 'Data pilihan sudah tidak tersedia. Muat ulang halaman.');
end $$;

-- Sesi menyimpan kelas, guru, dan mapelnya sendiri, jadi riwayat tetap utuh saat jadwalnya dihapus.
create or replace function private.hapus_jadwal(p_id text[]) returns integer
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare jumlah integer;
begin
  perform pg_advisory_xact_lock(hashtext('sia_jadwal'));
  -- Menahan guru membuka sesi baru dari jadwal yang sedang dihapus.
  perform 1 from public.jadwal where id = any(p_id) order by id for update;
  if exists (select 1 from public.sesi_absensi where id_jadwal = any(p_id) and status_sesi = 'aktif' and jam_ditutup > now()) then
    perform private.gagal('failed-precondition', 'Sesi absensi dari jadwal ini masih berjalan. Tunggu hingga sesi ditutup.');
  end if;
  update public.sesi_absensi set id_jadwal = null where id_jadwal = any(p_id);
  delete from public.jadwal where id = any(p_id);
  get diagnostics jumlah = row_count;
  return jumlah;
end $$;

-- Memakai pemeriksaan yang sama dengan formulir. Satu baris gagal membatalkan semuanya.
create or replace function private.impor_master(p_jenis text, data jsonb) returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare r record; pesan text; kode text; jumlah integer := 0;
begin
  perform private.masuk('admin');
  if coalesce(jsonb_typeof(data -> 'rows'), '') <> 'array' or jsonb_array_length(data -> 'rows') not between 1 and 500 then
    perform private.gagal('invalid-argument', 'Impor mendukung 1 hingga 500 ' || p_jenis || ' per berkas.');
  end if;
  for r in select value, coalesce(value ->> 'baris', (ordinality + 1)::text) as baris
    from jsonb_array_elements(data -> 'rows') with ordinality order by ordinality loop
    begin
      perform public."simpanMaster"(jsonb_build_object('jenis', p_jenis, 'nilai', r.value));
    exception when raise_exception then
      get stacked diagnostics pesan = message_text, kode = pg_exception_hint;
      perform private.gagal(kode, 'Baris ' || left(r.baris, 6) || ': ' || pesan);
    end;
    jumlah := jumlah + 1;
  end loop;
  return jsonb_build_object('jumlah', jumlah);
end $$;
create or replace function public."imporJadwal"(data jsonb default '{}') returns jsonb
language sql security definer set search_path = public, private, pg_temp as $$ select private.impor_master('jadwal', data) $$;
create or replace function public."imporGuru"(data jsonb default '{}') returns jsonb
language sql security definer set search_path = public, private, pg_temp as $$ select private.impor_master('guru', data) $$;

-- Pergantian semester: menghapus semua jadwal, atau jadwal satu kelas. Tanpa jumlah, hanya menghitung.
create or replace function public."kosongkanJadwal"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare v_kelas text := private.kunci(data, 'kelas', false); daftar text[];
begin
  perform private.masuk('admin');
  perform pg_advisory_xact_lock(hashtext('sia_jadwal'));
  select coalesce(array_agg(id), '{}') into daftar from public.jadwal where v_kelas is null or id_kelas = v_kelas;
  if data ->> 'jumlah' is null then return jsonb_build_object('jumlah', cardinality(daftar)); end if;
  if data ->> 'jumlah' <> cardinality(daftar)::text then
    perform private.gagal('failed-precondition', 'Jadwal baru saja berubah. Muat ulang halaman, lalu coba lagi.');
  end if;
  return jsonb_build_object('jumlah', private.hapus_jadwal(daftar));
end $$;

create or replace function public."hapusMaster"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare jenis text := data ->> 'jenis'; v_id text := private.kunci(data, 'id'); pemakai text; terhubung uuid; jumlah integer;
begin
  perform private.masuk('admin');
  if jenis is null or jenis not in ('siswa','guru','kelas','mata_pelajaran','jadwal') then
    perform private.gagal('invalid-argument', 'Jenis data tidak dikenal.');
  end if;
  if jenis in ('siswa','guru') then
    execute format('select uid from public.%I where id = $1', jenis) into terhubung using v_id;
    if terhubung is not null then perform private.gagal('failed-precondition', 'Data masih terhubung ke akun.'); end if;
  end if;
  if jenis = 'jadwal' then
    jumlah := private.hapus_jadwal(array[v_id]);
  else
    execute format('delete from public.%I where id = $1', jenis) using v_id;
    get diagnostics jumlah = row_count;
  end if;
  if jumlah = 0 then perform private.gagal('not-found', 'Data sudah tidak tersedia.'); end if;
  return '{"ok":true}';
exception when foreign_key_violation then
  get stacked diagnostics pemakai = table_name;
  perform private.gagal('failed-precondition', case when jenis = 'siswa' then
    'Siswa ini punya riwayat absensi. Tandai lulus atau keluar, jangan dihapus.'
    else 'Data masih dipakai oleh ' || replace(pemakai, '_', ' ') || '.' end);
end $$;

create or replace function public."statusSiswa"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare v_status text := data ->> 'status';
begin
  perform private.masuk('admin');
  if v_status is null or v_status not in ('aktif','lulus','keluar') then
    perform private.gagal('invalid-argument', 'Pilih status siswa.');
  end if;
  update public.siswa set status_siswa = v_status where id = private.kunci(data, 'id');
  if not found then perform private.gagal('not-found', 'Data sudah tidak tersedia.'); end if;
  return '{"ok":true}';
end $$;

-- pindah: [{dari, ke, siswa: [id]}] atau [{dari, lulus: true, siswa: [id]}].
-- Semua kelas diproses dalam satu transaksi. Kelas asal ikut diperiksa,
-- jadi kiriman ulang ditolak dan siswa tidak naik dua kali.
create or replace function public."naikKelas"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare p jsonb; v_dari text; v_ke text; v_lulus boolean; v_siswa text[]; semua text[] := '{}'; jumlah integer; naik integer := 0; lulus integer := 0;
begin
  perform private.masuk('admin');
  if coalesce(jsonb_typeof(data -> 'pindah'), '') <> 'array' or jsonb_array_length(data -> 'pindah') not between 1 and 100 then
    perform private.gagal('invalid-argument', 'Pilih kelas yang akan diproses.');
  end if;
  perform pg_advisory_xact_lock(hashtext('sia_naik_kelas'));
  for p in select value from jsonb_array_elements(data -> 'pindah') loop
    v_dari := private.kunci(p, 'dari'); v_lulus := coalesce(p ->> 'lulus' = 'true', false);
    v_ke := private.kunci(p, 'ke', v_lulus is false);
    if v_ke = v_dari then perform private.gagal('invalid-argument', 'Kelas tujuan harus berbeda.'); end if;
    if not v_lulus and not exists (select 1 from public.kelas where id = v_ke) then
      perform private.gagal('invalid-argument', 'Kelas tujuan sudah tidak tersedia. Muat ulang halaman.');
    end if;
    if coalesce(jsonb_typeof(p -> 'siswa'), '') <> 'array' or jsonb_array_length(p -> 'siswa') not between 1 and 1000 then
      perform private.gagal('invalid-argument', 'Pilih siswa yang akan diproses.');
    end if;
    if exists (select 1 from public.sesi_absensi where status_sesi = 'aktif' and jam_ditutup > now()
        and (id_kelas = v_dari or (not v_lulus and id_kelas = v_ke))) then
      perform private.gagal('failed-precondition', 'Masih ada sesi absensi berjalan. Tunggu hingga sesi ditutup.');
    end if;
    select array_agg(distinct value) into v_siswa from jsonb_array_elements_text(p -> 'siswa');
    -- Siswa yang baru dipindah tidak boleh terbawa lagi oleh kelas berikutnya.
    if semua && v_siswa then perform private.gagal('invalid-argument', 'Ada siswa yang dipilih di dua kelas.'); end if;
    semua := semua || v_siswa;
    update public.siswa set id_kelas = case when v_lulus then id_kelas else v_ke end,
      status_siswa = case when v_lulus then 'lulus' else status_siswa end
    where id = any(v_siswa) and id_kelas = v_dari and status_siswa = 'aktif';
    get diagnostics jumlah = row_count;
    if jumlah <> cardinality(v_siswa) then
      perform private.gagal('failed-precondition', 'Data siswa sudah berubah. Muat ulang halaman lalu periksa lagi.');
    end if;
    if v_lulus then lulus := lulus + jumlah; else naik := naik + jumlah; end if;
  end loop;
  return jsonb_build_object('naik', naik, 'lulus', lulus);
end $$;

create or replace function public."imporSiswa"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare r record; b jsonb; awalan text; jumlah integer := 0;
begin
  perform private.masuk('admin');
  if coalesce(jsonb_typeof(data -> 'rows'), '') <> 'array' or jsonb_array_length(data -> 'rows') not between 1 and 500 then
    perform private.gagal('invalid-argument', 'Impor mendukung 1 hingga 500 siswa per berkas.');
  end if;
  for r in select value, ordinality from jsonb_array_elements(data -> 'rows') with ordinality loop
    b := r.value; awalan := 'Baris ' || (r.ordinality + 1) || ' ';
    if private.teks(b,'nisn',awalan||'NISN') !~ '^\d{10}$' or private.teks(b,'jenis_kelamin',awalan||'jenis kelamin') not in ('L','P') then
      perform private.gagal('invalid-argument', 'Periksa NISN 10 angka dan jenis kelamin L/P pada baris ' || (r.ordinality + 1) || '.');
    end if;
    if not exists (select 1 from public.kelas where id = private.kunci(b,'id_kelas')) then
      perform private.gagal('invalid-argument', 'Kelas tidak ditemukan pada baris ' || (r.ordinality + 1) || ': ' || (b ->> 'id_kelas') || '.');
    end if;
    begin
      insert into public.siswa (id, nisn, nis, nama_siswa, jenis_kelamin, alamat, id_kelas, nama_ortu, no_hp_ortu)
      values ('nisn_' || btrim(b ->> 'nisn'), private.teks(b,'nisn','NISN'), private.teks(b,'nis',awalan||'NIS',false),
        private.teks(b,'nama_siswa',awalan||'nama siswa'), private.teks(b,'jenis_kelamin','Jenis kelamin'),
        private.teks(b,'alamat',awalan||'alamat',false), private.kunci(b,'id_kelas'),
        private.teks(b,'nama_ortu',awalan||'nama orang tua',false), private.teks(b,'no_hp_ortu',awalan||'nomor HP',false));
    exception when unique_violation then
      perform private.gagal('already-exists', 'NISN sudah terdaftar atau ganda: ' || (b ->> 'nisn') || '.');
    end;
    jumlah := jumlah + 1;
  end loop;
  return jsonb_build_object('jumlah', jumlah);
end $$;

-- --------------------------------------------------------- Jadwal, sesi
create or replace function public."jadwalSaya"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('guru','siswa');
begin
  return jsonb_build_object('terlewat', case when akun.role = 'guru' then private.terlewat((private.guru_saya(akun.uid)).id) end, 'hari', extract(dow from private.hari_ini())::integer, 'tanggal', private.hari_ini(), 'libur', private.libur(private.hari_ini()),
    'rows', case akun.role when 'guru' then private.jadwal_json((private.guru_saya(akun.uid)).id, null)
      else (select case when w.status_siswa = 'aktif' then private.jadwal_json(null, w.id_kelas) else '[]' end
        from private.siswa_saya(akun.uid) w) end);
end $$;

create or replace function public."buatSesi"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare
  akun public.users := private.masuk('guru'); g public.guru := private.guru_saya(akun.uid);
  j public.jadwal; hari date := private.hari_ini(); manual boolean := coalesce(data ->> 'mode', '') = 'manual';
  durasi integer; batas integer; buka timestamptz; akhir timestamptz; v_id text; v_token text;
begin
  if not manual then
    if coalesce(data ->> 'durasi', '') not in ('5','10','15','30') or coalesce(data ->> 'batas', '') not in ('5','10','15') then
      perform private.gagal('invalid-argument', 'Pilih durasi dan batas tepat waktu.');
    end if;
    durasi := (data ->> 'durasi')::integer; batas := (data ->> 'batas')::integer;
  end if;
  if data ->> 'tanggal' is not null and data ->> 'tanggal' <> hari::text then
    perform private.gagal('failed-precondition', 'Absensi hanya bisa dibuka pada tanggal pelajaran.');
  end if;
  if private.libur(hari) is not null then perform private.gagal('failed-precondition', 'Hari ini libur: ' || private.libur(hari) || '.'); end if;
  select * into j from public.jadwal where id = private.kunci(data, 'id_jadwal') for share;
  if j.id is null or j.id_guru <> g.id then perform private.gagal('permission-denied', 'Jadwal ini bukan milik Anda.'); end if;
  buka := (hari::text || ' ' || j.jam_mulai)::timestamp at time zone 'Asia/Jakarta';
  akhir := (hari::text || ' ' || j.jam_selesai)::timestamp at time zone 'Asia/Jakarta';
  if (case when j.tanggal_jadwal is null then j.hari <> extract(dow from hari) else j.tanggal_jadwal <> hari end)
     or now() < buka or now() >= akhir then
    perform private.gagal('failed-precondition', 'Sesi hanya bisa dibuka saat jam pelajaran.');
  end if;
  v_id := j.id || '_' || hari::text;
  insert into public.sesi_absensi (id, id_jadwal, id_kelas, id_guru, id_mapel, tanggal, jam_dibuka, jam_ditutup, batas_tepat_waktu, mode_absensi)
  values (v_id, j.id, j.id_kelas, g.id, j.id_mapel, hari, now(),
    case when manual then akhir else least(akhir, now() + make_interval(mins => durasi)) end,
    case when manual then akhir else now() + make_interval(mins => batas) end,
    case when manual then 'manual' else 'qr' end)
  on conflict (id) do nothing;
  if not found then perform private.gagal('already-exists', 'Sesi jadwal ini sudah dibuat.'); end if;
  if not manual then
    v_token := private.acak();
    insert into private.sesi_rahasia(id_sesi, token, diputar) values (v_id, v_token, now());
  end if;
  perform private.terapkan_izin(v_id);
  return jsonb_build_object('id_sesi', v_id, 'token', v_token);
end $$;

create or replace function public."sesiSaya"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('guru','siswa'); v_guru text; v_kelas text; s record;
begin
  if akun.role = 'guru' then v_guru := (private.guru_saya(akun.uid)).id;
  else v_kelas := (private.siswa_saya(akun.uid)).id_kelas; end if;
  for s in select id from public.sesi_absensi where status_sesi = 'aktif' and jam_ditutup <= now()
      and (id_guru = v_guru or id_kelas = v_kelas) loop
    perform private.tutup_sesi(s.id);
  end loop;
  return jsonb_build_object('rows', coalesce((select jsonb_agg(private.sesi_json(x.id) order by x.jam_dibuka)
    from public.sesi_absensi x where x.tanggal = private.hari_ini() and (x.id_guru = v_guru
      or (x.id_kelas = v_kelas and x.mode_absensi = 'qr'))), '[]'));
end $$;

-- QR berganti tiap 5 detik. Token lama masih diterima 2 detik.
create or replace function public."tokenSesi"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('guru'); v_id text := private.kunci(data, 'id_sesi');
  s public.sesi_absensi; r private.sesi_rahasia; baru text;
begin
  select * into s from public.sesi_absensi where id = v_id for share;
  if s.id is null or s.id_guru <> (private.guru_saya(akun.uid)).id then
    perform private.gagal('permission-denied', 'Sesi tidak dapat dibuka.');
  end if;
  if s.status_sesi <> 'aktif' or s.jam_ditutup <= now() then perform private.gagal('deadline-exceeded', 'QR sudah berakhir.'); end if;
  if s.mode_absensi = 'manual' then perform private.gagal('failed-precondition', 'Sesi ini memakai absensi manual.'); end if;
  select * into r from private.sesi_rahasia where id_sesi = v_id for update;
  if r.diputar + interval '5 seconds' > now() then
    return jsonb_build_object('token', r.token, 'refreshAfterMs',
      ceil(extract(epoch from r.diputar + interval '5 seconds' - now()) * 1000)::integer);
  end if;
  baru := private.acak();
  insert into private.sesi_rahasia(id_sesi, token, diputar) values (v_id, baru, now())
  on conflict (id_sesi) do update set token = baru, diputar = now(), token_lama = r.token,
    token_lama_sampai = least(now() + interval '2 seconds', r.diputar + interval '7 seconds');
  return jsonb_build_object('token', baru, 'refreshAfterMs', 5000);
end $$;

create or replace function public."tambahWaktuSesi"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('guru'); s public.sesi_absensi; selesai text; akhir timestamptz;
begin
  select * into s from public.sesi_absensi where id = private.kunci(data, 'id_sesi') for update;
  if s.id is null or s.id_guru <> (private.guru_saya(akun.uid)).id then
    perform private.gagal('permission-denied', 'Sesi ini bukan milik Anda.');
  end if;
  if s.status_sesi <> 'aktif' or s.jam_ditutup <= now() then perform private.gagal('deadline-exceeded', 'QR sudah berakhir.'); end if;
  select jam_selesai into selesai from public.jadwal where id = s.id_jadwal;
  if selesai is null then perform private.gagal('failed-precondition', 'Jadwal sesi sudah tidak tersedia.'); end if;
  akhir := least(s.jam_ditutup + interval '5 minutes', s.jam_dibuka + interval '60 minutes',
    (s.tanggal::text || ' ' || selesai)::timestamp at time zone 'Asia/Jakarta');
  if akhir <= s.jam_ditutup then
    perform private.gagal('failed-precondition', 'Batas jam pelajaran atau durasi sesi sudah tercapai.');
  end if;
  update public.sesi_absensi set jam_ditutup = akhir where id = s.id;
  return jsonb_build_object('jam_ditutup', private.ms(akhir));
end $$;

create or replace function public."tutupSesi"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('guru');
begin
  return jsonb_build_object('alpa', private.tutup_sesi(private.kunci(data, 'id_sesi'), akun.uid));
end $$;

-- Sesi yang sudah ditutup: admin kapan saja, guru pemilik sesi hingga 7 hari.
create or replace function private.boleh_koreksi(akun public.users, s public.sesi_absensi) returns boolean
language sql stable security definer set search_path = public, private, pg_temp as $$
  select coalesce(akun.role = 'admin' or (akun.role = 'guru' and s.tanggal >= private.hari_ini() - 7
    and exists (select 1 from public.guru where id = s.id_guru and uid = akun.uid)), false) $$;

create or replace function public."daftarHadir"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('guru','admin','kepala_sekolah'); v_id text := private.kunci(data, 'id_sesi');
  s public.sesi_absensi; g public.guru;
begin
  select * into s from public.sesi_absensi where id = v_id;
  if s.id is null then perform private.gagal('not-found', 'Sesi tidak ditemukan.'); end if;
  if akun.role = 'guru' then
    g := private.guru_saya(akun.uid);
    if s.id_guru <> g.id and s.id_kelas is distinct from g.wali_kelas_id_kelas then
      perform private.gagal('permission-denied', 'Sesi berada di luar cakupan Anda.');
    end if;
  end if;
  if s.status_sesi = 'aktif' and s.jam_ditutup <= now() then perform private.tutup_sesi(v_id); s.status_sesi := 'ditutup'; end if;
  -- Sesi yang sudah ditutup memakai siswa yang tercatat, jadi tidak berubah saat siswa pindah kelas.
  return jsonb_build_object('session', private.sesi_json(v_id),
    'bisa_dikoreksi', s.status_sesi = 'ditutup' and private.boleh_koreksi(akun, s), 'rows', coalesce((
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', coalesce(a.id, w.id), 'id_siswa', w.id, 'siswa', w.nama_siswa,
      'nisn', w.nisn, 'status_absensi', a.status_absensi, 'jam_absen', private.ms(a.jam_absen), 'keterangan', a.keterangan,
      'dikunci', a.dikunci, 'jam_datang', (select private.ms(h.jam_datang) from public.absensi_harian h where h.tanggal = s.tanggal and h.id_siswa = w.id),
      'lampiran', case when a.lampiran_path is not null then true end,
      'koreksi', (select jsonb_build_object('oleh', x.nama, 'dari', x.dari, 'waktu', private.ms(x.waktu))
        from private.koreksi_absensi x where x.id_absensi = a.id order by x.id desc limit 1))) order by w.nama_siswa)
    from public.siswa w left join public.absensi a on a.id_sesi = v_id and a.id_siswa = w.id
    where case when s.status_sesi = 'ditutup' then a.id is not null
      else w.id_kelas = s.id_kelas and (w.status_siswa = 'aktif' or a.id is not null) end), '[]'));
end $$;

-- ------------------------------------------------------- Pindai QR siswa
create or replace function private.periksa_qr(data jsonb, w public.siswa, konfirmasi boolean)
returns public.sesi_absensi language plpgsql security definer set search_path = public, private, pg_temp as $$
declare v_id text := private.kunci(data, 'id_sesi'); pakai_bukti boolean := konfirmasi and data ->> 'bukti_pindai' is not null;
  kode text := private.teks(data, case when pakai_bukti then 'bukti_pindai' else 'token' end, 'Kode QR');
  s public.sesi_absensi; ada public.absensi; cocok boolean;
begin
  select * into s from public.sesi_absensi where id = v_id for share;
  if pakai_bukti then
    select exists (select 1 from private.bukti_pindai where id_sesi = v_id and id_siswa = w.id
      and token = kode and kedaluwarsa > now()) into cocok;
  else
    select exists (select 1 from private.sesi_rahasia where id_sesi = v_id and (
      (token = kode and diputar + interval '7 seconds' > now()) or (token_lama = kode and token_lama_sampai > now()))) into cocok;
  end if;
  select * into ada from public.absensi where id_sesi = v_id and id_siswa = w.id;
  if s.status_sesi = 'ditutup' and ada.id is null then
    perform private.gagal('deadline-exceeded', 'QR sudah berakhir. Minta guru membuka sesi baru.');
  end if;
  if s.id is null or not cocok then perform private.gagal('invalid-argument', 'QR tidak valid. Pindai QR dari guru.'); end if;
  if w.id_kelas <> s.id_kelas then perform private.gagal('permission-denied', 'QR ini untuk kelas lain.'); end if;
  if s.status_sesi <> 'aktif' or s.jam_ditutup <= now() then
    perform private.gagal('deadline-exceeded', 'QR sudah berakhir. Minta guru membuka sesi baru.');
  end if;
  if ada.id is not null then
    perform private.gagal('already-exists', 'Anda sudah absen di sesi ini.',
      jsonb_build_object('status', ada.status_absensi, 'stamp', private.ms(ada.jam_absen)));
  end if;
  return s;
end $$;

create or replace function public."validasiQr"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('siswa'); w public.siswa := private.siswa_aktif(akun.uid);
  s public.sesi_absensi := private.periksa_qr(data, w, false); bukti text := private.acak();
begin
  insert into private.bukti_pindai(id_sesi, id_siswa, token, kedaluwarsa)
  values (s.id, w.id, bukti, least(now() + interval '30 seconds', s.jam_ditutup))
  on conflict (id_sesi, id_siswa) do update set token = excluded.token, kedaluwarsa = excluded.kedaluwarsa;
  return private.sesi_json(s.id) || jsonb_build_object('bukti_pindai', bukti,
    'status', case when now() <= s.batas_tepat_waktu then 'hadir' else 'terlambat' end);
end $$;

create or replace function public."konfirmasiAbsensi"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('siswa'); w public.siswa := private.siswa_aktif(akun.uid);
  s public.sesi_absensi := private.periksa_qr(data, w, true);
  hasil text := case when now() <= s.batas_tepat_waktu then 'hadir' else 'terlambat' end;
begin
  insert into public.absensi(id, id_sesi, id_siswa, status_absensi, dicatat_oleh)
  values (s.id || '_' || w.id, s.id, w.id, hasil, 'siswa') on conflict (id_sesi, id_siswa) do nothing;
  if not found then
    perform private.gagal('already-exists', 'Anda sudah absen di sesi ini.', (select jsonb_build_object('status', status_absensi,
      'stamp', private.ms(jam_absen)) from public.absensi where id_sesi = s.id and id_siswa = w.id));
  end if;
  perform private.beri_tahu(akun.uid, 'Absensi berhasil dicatat', initcap(hasil));
  return jsonb_build_object('status', hasil, 'waktu', private.ms(now()));
end $$;

-- ------------------------------------------- Absensi manual dan lampiran
-- Path lampiran: {id_sesi}/{id_siswa}/{nama acak}
create or replace function private.kelola_lampiran(p_nama text, harus_aktif boolean) returns boolean
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare akun public.users; s public.sesi_absensi;
begin
  select * into akun from public.users where uid = auth.uid() and status = 'aktif';
  select * into s from public.sesi_absensi where id = split_part(p_nama, '/', 1);
  return coalesce(p_nama ~ '^[a-zA-Z0-9_-]+/[a-zA-Z0-9_-]+/[a-zA-Z0-9]{16,64}$'
    and (akun.role = 'admin' or akun.role = 'guru' and exists (select 1 from public.guru where id = s.id_guru and uid = akun.uid))
    and (not harus_aktif or (s.status_sesi = 'aktif' and s.jam_ditutup > now()
      and exists (select 1 from public.siswa where id = split_part(p_nama, '/', 2) and id_kelas = s.id_kelas and status_siswa = 'aktif'))
      or (s.status_sesi = 'ditutup' and private.boleh_koreksi(akun, s)
      and exists (select 1 from public.absensi where id_sesi = s.id and id_siswa = split_part(p_nama, '/', 2)))), false);
end $$;

create or replace function private.baca_lampiran(p_nama text) returns boolean
language sql stable security definer set search_path = public, private, pg_temp as $$
  select exists (
    select 1 from public.absensi a join public.sesi_absensi s on s.id = a.id_sesi
      join public.siswa w on w.id = a.id_siswa join public.users u on u.uid = auth.uid() and u.status = 'aktif'
      left join public.guru g on g.uid = u.uid
    where a.lampiran_path = p_nama and (u.role in ('admin','kepala_sekolah') or (u.role = 'siswa' and w.uid = u.uid)
      or (u.role = 'guru' and (s.id_guru = g.id or s.id_kelas = g.wali_kelas_id_kelas)))) $$;

create or replace function private.lampiran_dipakai(p_nama text) returns boolean
language sql stable security definer set search_path = public, private, pg_temp as $$
  select exists (select 1 from public.absensi where lampiran_path = p_nama) $$;

drop function if exists private.simpan_absensi(jsonb, public.users, text[]);
create or replace function private.simpan_absensi(data jsonb, akun public.users, boleh text[], koreksi boolean) returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare
  v_sesi text := private.kunci(data, 'id_sesi'); v_siswa text := private.kunci(data, 'id_siswa'); v_status text := data ->> 'status';
  beralasan boolean := coalesce(v_status in ('izin','sakit'), false); catatan text; s public.sesi_absensi; lama public.absensi;
  berkas jsonb := nullif(data -> 'lampiran', 'null'); v_path text; v_nama text; v_tipe text;
begin
  if v_status is null or not (v_status = any(boleh)) then perform private.gagal('invalid-argument', 'Status absensi tidak valid.'); end if;
  catatan := coalesce(private.teks(data, 'keterangan', case when koreksi then 'Alasan koreksi' else 'Keterangan' end, beralasan or koreksi), '');
  if berkas is not null and not beralasan then perform private.gagal('invalid-argument', 'Lampiran hanya untuk Izin atau Sakit.'); end if;
  select * into s from public.sesi_absensi where id = v_sesi for update;
  if s.id is null or not (exists (select 1 from public.siswa where id = v_siswa and id_kelas = s.id_kelas and status_siswa = 'aktif')
      or (koreksi and exists (select 1 from public.absensi where id_sesi = v_sesi and id_siswa = v_siswa))) then
    perform private.gagal('not-found', 'Sesi atau siswa tidak ditemukan.');
  end if;
  if akun.role = 'guru' and s.id_guru <> (private.guru_saya(akun.uid)).id then
    perform private.gagal('permission-denied', 'Sesi ini bukan milik Anda.');
  end if;
  if koreksi then
    if s.status_sesi = 'aktif' and s.jam_ditutup > now() then
      perform private.gagal('failed-precondition', 'Sesi masih berjalan. Ubah absensi lewat daftar sesi.');
    elsif not private.boleh_koreksi(akun, s) then
      perform private.gagal('failed-precondition', 'Batas koreksi guru 7 hari sudah lewat. Hubungi admin.');
    end if;
    if s.status_sesi = 'aktif' then perform private.tutup_sesi(v_sesi); end if;
  end if;
  select * into lama from public.absensi where id_sesi = v_sesi and id_siswa = v_siswa;
  if koreksi and lama.id is null then
    perform private.gagal('not-found', 'Siswa tidak tercatat pada sesi ini.');
  elsif not koreksi and (s.status_sesi <> 'aktif' or s.jam_ditutup <= now() or coalesce(lama.dikunci, false)) then
    perform private.gagal('failed-precondition', 'Data sesi sudah dikunci atau durasi sesi telah berakhir.');
  end if;
  if berkas is not null then
    v_path := berkas ->> 'path'; v_tipe := berkas ->> 'type';
    v_nama := regexp_replace(private.teks(berkas, 'name', 'Nama lampiran'), '[/\\:*?"<>|[:cntrl:]]', '_', 'g');
    if v_tipe is null or v_tipe not in ('application/pdf','image/png','image/jpeg')
       or not coalesce(starts_with(v_path, v_sesi || '/' || v_siswa || '/'), false)
       or not exists (select 1 from storage.objects where bucket_id = 'lampiran' and name = v_path) then
      perform private.gagal('invalid-argument', 'Lampiran belum terunggah. Pilih berkas lagi.');
    end if;
  elsif beralasan then
    v_path := lama.lampiran_path; v_nama := lama.lampiran_nama; v_tipe := lama.lampiran_tipe;
  end if;
  insert into public.absensi(id, id_sesi, id_siswa, status_absensi, dicatat_oleh, keterangan, lampiran_path, lampiran_nama, lampiran_tipe)
  values (v_sesi || '_' || v_siswa, v_sesi, v_siswa, v_status, akun.role, catatan, v_path, v_nama, v_tipe)
  on conflict (id_sesi, id_siswa) do update set status_absensi = excluded.status_absensi, dicatat_oleh = excluded.dicatat_oleh,
    keterangan = excluded.keterangan, jam_absen = case when koreksi then absensi.jam_absen else now() end, lampiran_path = excluded.lampiran_path,
    lampiran_nama = excluded.lampiran_nama, lampiran_tipe = excluded.lampiran_tipe, dari_gerbang = false;
  if koreksi then
    insert into private.koreksi_absensi(id_absensi, uid, nama, dari, ke, alasan)
    values (lama.id, akun.uid, akun.nama, lama.status_absensi, v_status, catatan);
    if lama.status_absensi <> v_status then
      perform private.beri_tahu((select uid from public.siswa where id = v_siswa), 'Absensi dikoreksi',
        (select nama_mapel from public.mata_pelajaran where id = s.id_mapel) || ' ' || to_char(s.tanggal, 'DD/MM/YYYY') || ': '
        || initcap(lama.status_absensi) || ' menjadi ' || initcap(v_status) || '.');
    end if;
  end if;
  -- Aplikasi menghapus berkas lama yang sudah tidak dipakai.
  return jsonb_build_object('ok', true, 'hapus_lampiran',
    case when lama.lampiran_path is distinct from v_path then lama.lampiran_path end);
end $$;

create or replace function public."simpanAbsensiManual"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
begin
  return private.simpan_absensi(data, private.masuk('guru'), array['hadir','terlambat','izin','sakit','alpa'], false);
end $$;
create or replace function public."koreksiAbsensi"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
begin
  return private.simpan_absensi(data, private.masuk('guru','admin'), array['hadir','terlambat','izin','sakit','alpa'], true);
end $$;
create or replace function public."inputIzinSakit"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
begin
  return private.simpan_absensi(data, private.masuk('guru','admin'), array['izin','sakit'], false);
end $$;

create or replace function public."bukaLampiran"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare a public.absensi;
begin
  perform private.masuk('admin','guru','siswa','kepala_sekolah');
  select * into a from public.absensi where id = private.teks(data, 'id', 'ID');
  if a.id is null then perform private.gagal('not-found', 'Catatan tidak ditemukan.'); end if;
  if a.lampiran_path is null then perform private.gagal('not-found', 'Catatan ini tidak memiliki lampiran.'); end if;
  if not private.baca_lampiran(a.lampiran_path) then
    perform private.gagal('permission-denied', 'Lampiran berada di luar cakupan Anda.');
  end if;
  return jsonb_build_object('path', a.lampiran_path, 'name', a.lampiran_nama, 'type', a.lampiran_tipe);
end $$;

-- ------------------------------------------------------ Rekap dan beranda
create or replace function private.periode(data jsonb, out dari date, out sampai date)
language plpgsql stable set search_path = public, private, pg_temp as $$
begin
  dari := private.tanggal(coalesce(data ->> 'dari', (private.hari_ini() - 30)::text), 'Tanggal awal');
  sampai := private.tanggal(coalesce(data ->> 'sampai', private.hari_ini()::text), 'Tanggal akhir');
  if sampai < dari or sampai - dari > 366 then
    perform private.gagal('invalid-argument', 'Pilih rentang tanggal yang valid hingga satu tahun.');
  end if;
end $$;

-- Hasil dipadatkan: data sesi dan siswa hanya dikirim sekali, lalu dirangkai lagi oleh aplikasi.
create or replace function public."rekapAbsensi"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare
  akun public.users := private.masuk('admin','guru','siswa','kepala_sekolah');
  p record; g public.guru; v_siswa text; v_kelas text := private.kunci(data, 'kelas', false);
  v_mapel text := private.kunci(data, 'mapel', false); v_status text[]; v_terakhir text; batas constant integer := 60000; hasil jsonb;
begin
  select * into p from private.periode(data);
  if akun.role = 'guru' then g := private.guru_saya(akun.uid);
  elsif akun.role = 'siswa' then v_siswa := (private.siswa_saya(akun.uid)).id;
  end if;
  if akun.role <> 'siswa' then v_siswa := private.kunci(data, 'siswa', false); end if;
  if jsonb_typeof(data -> 'status') = 'array' and jsonb_array_length(data -> 'status') > 0 then
    select array_agg(value) into v_status from jsonb_array_elements_text(data -> 'status');
  end if;
  if data ->> 'sesi_terakhir' = 'true' and akun.role = 'guru' then
    select s.id into v_terakhir from public.sesi_absensi s where (s.id_guru = g.id or s.id_kelas = g.wali_kelas_id_kelas)
      and s.tanggal between p.dari and p.sampai and exists (select 1 from public.absensi where id_sesi = s.id)
      order by s.jam_dibuka desc limit 1;
    if v_terakhir is null then return '{"sesi":{},"siswa":{},"catatan":[]}'; end if;
  end if;
  -- Jumlah per siswa dihitung di database, jadi tidak terkena batas catatan.
  if data ->> 'ringkas' = 'true' then
    return jsonb_build_object('ringkas', coalesce((select jsonb_agg(x) from (
      select a.id_siswa, w.nama_siswa as siswa, w.nisn, s.id_kelas, k.nama_kelas as kelas, a.status_absensi, count(*) as n
      from public.sesi_absensi s join public.absensi a on a.id_sesi = s.id join public.siswa w on w.id = a.id_siswa
        join public.kelas k on k.id = s.id_kelas
      where s.tanggal between p.dari and p.sampai and (v_kelas is null or s.id_kelas = v_kelas)
        and (v_mapel is null or s.id_mapel = v_mapel) and (v_siswa is null or a.id_siswa = v_siswa)
        and (v_status is null or a.status_absensi = any(v_status))
        and (akun.role <> 'guru' or s.id_guru = g.id or s.id_kelas = g.wali_kelas_id_kelas)
      group by a.id_siswa, w.nama_siswa, w.nisn, s.id_kelas, k.nama_kelas, a.status_absensi) x), '[]'));
  end if;
  with c as materialized (
    select a.*, s.tanggal from public.sesi_absensi s join public.absensi a on a.id_sesi = s.id
    where s.tanggal between p.dari and p.sampai and (v_kelas is null or s.id_kelas = v_kelas)
      and (v_mapel is null or s.id_mapel = v_mapel) and (v_siswa is null or a.id_siswa = v_siswa)
      and (v_status is null or a.status_absensi = any(v_status)) and (v_terakhir is null or s.id = v_terakhir)
      and (akun.role <> 'guru' or s.id_guru = g.id or s.id_kelas = g.wali_kelas_id_kelas)
    limit batas + 1
  )
  select case when (select count(*) from c) > batas then null else jsonb_build_object(
    'sesi', coalesce((select jsonb_object_agg(x.id_sesi, private.sesi_json(x.id_sesi)) from (select distinct id_sesi from c) x), '{}'),
    'siswa', coalesce((select jsonb_object_agg(w.id, jsonb_build_array(w.nama_siswa, w.nisn))
      from public.siswa w where w.id in (select id_siswa from c)), '{}'),
    'catatan', coalesce((select jsonb_agg(jsonb_build_array(id_sesi, id_siswa, status_absensi, private.ms(jam_absen),
      keterangan, lampiran_path is not null) order by tanggal desc, jam_absen desc) from c), '[]')) end into hasil;
  if hasil is null then
    perform private.gagal('resource-exhausted', 'Data terlalu besar. Pilih satu kelas atau persempit periode.');
  end if;
  return hasil;
end $$;

-- Ringkasan beranda dihitung di database, jadi tidak terpengaruh jumlah catatan.
create or replace function public."ringkasanAbsensi"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin','kepala_sekolah'); p record;
begin
  select * into p from private.periode(data);
  return jsonb_build_object(
    'rows', coalesce((select jsonb_agg(x) from (
      select private.ms(private.awal_hari(s.tanggal)) as tanggal, k.nama_kelas as kelas, a.status_absensi, count(*) as n
      from public.sesi_absensi s join public.absensi a on a.id_sesi = s.id join public.kelas k on k.id = s.id_kelas
      where s.tanggal between p.dari and p.sampai group by s.tanggal, k.nama_kelas, a.status_absensi
      order by s.tanggal, k.nama_kelas) x), '[]'),
    'siswa', case when akun.role = 'kepala_sekolah' then coalesce((select jsonb_agg(x) from (
      select a.id_siswa, w.nama_siswa as siswa, k.nama_kelas as kelas, a.status_absensi, count(*) as n
      from public.sesi_absensi s join public.absensi a on a.id_sesi = s.id join public.siswa w on w.id = a.id_siswa
        join public.kelas k on k.id = s.id_kelas
      where s.tanggal between p.dari and p.sampai group by a.id_siswa, w.nama_siswa, k.nama_kelas, a.status_absensi
      order by k.nama_kelas, w.nama_siswa) x), '[]') else '[]' end);
end $$;

create or replace function public."filterRekap"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin','guru','siswa','kepala_sekolah'); g public.guru; w public.siswa;
  semua boolean := akun.role in ('admin','kepala_sekolah');
begin
  if akun.role = 'guru' then g := private.guru_saya(akun.uid); end if;
  if akun.role = 'siswa' then w := private.siswa_saya(akun.uid); end if;
  return (with j as (select id_kelas, id_mapel from public.jadwal
      where id_guru = g.id or id_kelas = g.wali_kelas_id_kelas or id_kelas = w.id_kelas
    -- Kelas dan mapel dari jadwal yang sudah dihapus tetap bisa dipilih.
    union select id_kelas, id_mapel from public.sesi_absensi
      where id_guru = g.id or id_kelas = g.wali_kelas_id_kelas or id_kelas = w.id_kelas)
    select jsonb_build_object(
      -- Nama untuk kolom tanda tangan laporan.
      'kepala_sekolah', case when akun.role <> 'siswa' then
        (select nama from public.users where role = 'kepala_sekolah' and status = 'aktif' order by dibuat_pada desc limit 1) end,
      'kelas', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'nama', nama_kelas,
          'wali', (select min(nama_guru) from public.guru where wali_kelas_id_kelas = kelas.id)) order by nama_kelas)
        from public.kelas where semua or id in (select id_kelas from j)), '[]'),
      'mapel', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'nama', nama_mapel) order by nama_mapel)
        from public.mata_pelajaran where semua or id in (select id_mapel from j)), '[]')));
end $$;

create or replace function public."berandaData"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare hari date := private.hari_ini(); h record; b record; v_gerbang jsonb;
begin
  perform private.masuk('admin','kepala_sekolah');
  select jsonb_build_object('siswa', count(*), 'datang', count(d.jam_datang), 'terlambat', count(*) filter (where d.status_absensi = 'terlambat'),
      'izin', count(*) filter (where d.status_absensi in ('izin','sakit')), 'alpa', count(*) filter (where d.status_absensi = 'alpa'),
      'belum', count(*) filter (where d.id is null), 'pulang', count(d.jam_pulang),
      'libur', private.libur(hari),
      'hari_sekolah', private.libur(hari) is null and (select extract(dow from hari)::smallint = any(p.hari_aktif) from public.pengaturan_gerbang p)) into v_gerbang
    from public.siswa w left join public.absensi_harian d on d.id_siswa = w.id and d.tanggal = hari where w.status_siswa = 'aktif';
  select count(*) as semua, count(*) filter (where a.status_absensi in ('hadir','terlambat')) as hadir,
    count(*) filter (where a.status_absensi = 'alpa') as alpa into h
    from public.sesi_absensi s join public.absensi a on a.id_sesi = s.id where s.tanggal = hari;
  select count(*) as semua, count(*) filter (where a.status_absensi in ('hadir','terlambat')) as hadir into b
    from public.sesi_absensi s join public.absensi a on a.id_sesi = s.id where s.tanggal >= date_trunc('month', hari)::date;
  return jsonb_build_object('totals', jsonb_build_array(
      (select count(*) from public.siswa where status_siswa = 'aktif'), (select count(*) from public.guru), (select count(*) from public.kelas),
      (select count(*) from public.sesi_absensi where status_sesi = 'aktif' and jam_ditutup > now()),
      h.semua, h.hadir, h.alpa, b.semua, b.hadir),
    'gerbang', v_gerbang,
    'pelajaran', (select jsonb_build_object('jumlah', count(*), 'kosong', count(*) filter (where status = 'kosong'),
      'belum_dibuka', count(*) filter (where status = 'belum_dibuka')) from private.pantau(hari)),
    'sessions', coalesce((select jsonb_agg(private.sesi_json(id) order by jam_dibuka) from (select id, jam_dibuka
      from public.sesi_absensi where status_sesi = 'aktif' and jam_ditutup > now() order by jam_dibuka limit 30) x), '[]'));
end $$;

-- ------------------------------- Khusus Edge Function (kunci service_role)
create or replace function public."daftarkanAkun"(data jsonb) returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare v_uid uuid := (data ->> 'uid')::uuid; v_role text := data ->> 'role'; jumlah integer;
begin
  insert into public.users(uid, username, nama, role) values (v_uid, data ->> 'username', data ->> 'nama', v_role);
  if v_role in ('siswa','guru') then
    execute format('update public.%I set uid = $1 where id = $2 and uid is null', v_role) using v_uid, data ->> 'profil';
    get diagnostics jumlah = row_count;
    if jumlah = 0 then perform private.gagal('failed-precondition', 'Profil tidak tersedia atau sudah terhubung.'); end if;
  end if;
  perform private.beri_tahu((data ->> 'pembuat')::uuid, 'Akun baru dibuat', data ->> 'nama');
  return '{"ok":true}';
exception when unique_violation then
  perform private.gagal('already-exists', 'Username sudah digunakan.');
end $$;

create or replace function public."ubahStatusAkun"(data jsonb) returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
begin
  update public.users set status = data ->> 'status' where uid = (data ->> 'uid')::uuid;
  if not found then perform private.gagal('not-found', 'Akun sudah tidak tersedia.'); end if;
  return '{"ok":true}';
end $$;

-- =====================================================================
-- Absensi gerbang: datang dan pulang sekali sehari untuk siswa
-- =====================================================================
create table if not exists public.pengaturan_gerbang (
  id boolean primary key default true check (id),
  datang_mulai text not null default '06:00',
  datang_batas text not null default '07:00',
  datang_tutup text not null default '09:00',
  pulang_mulai text not null default '14:00',
  pulang_tutup text not null default '15:00',
  hari_aktif smallint[] not null default '{1,2,3,4,5,6}'
);
insert into public.pengaturan_gerbang(id) values (true) on conflict do nothing;
create table if not exists public.absensi_harian (
  id text primary key,
  tanggal date not null,
  id_siswa text not null references public.siswa(id),
  id_kelas text not null references public.kelas(id),
  status_absensi text not null check (status_absensi in ('hadir','terlambat','izin','sakit','alpa')),
  jam_datang timestamptz,
  jam_pulang timestamptz,
  menit_terlambat integer not null default 0,
  dicatat_oleh text not null check (dicatat_oleh in ('siswa','admin')),
  keterangan text not null default '',
  unique (tanggal, id_siswa),
  check ((jam_datang is not null) = (status_absensi in ('hadir','terlambat'))),
  check (jam_pulang is null or jam_pulang >= jam_datang)
);
create index if not exists absensi_harian_siswa_idx on public.absensi_harian(id_siswa);
create index if not exists absensi_harian_kelas_idx on public.absensi_harian(id_kelas);
-- Hari libur: gerbang tutup, sesi tidak dapat dibuka, dan Alpa gerbang tidak dapat ditandai.
create table if not exists public.hari_libur (
  tanggal date primary key,
  nama text not null check (length(nama) between 1 and 80)
);
create table if not exists private.gerbang_rahasia (
  jenis text primary key check (jenis in ('datang','pulang')),
  token text not null,
  diputar timestamptz not null,
  token_lama text,
  token_lama_sampai timestamptz
);
do $$
declare t text;
begin
  foreach t in array array['public.pengaturan_gerbang','public.absensi_harian','public.hari_libur','private.gerbang_rahasia'] loop
    execute format('alter table %s enable row level security', t);
    execute format('revoke all on table %s from public, anon, authenticated', t);
    execute format('grant all on table %s to service_role', t);
  end loop;
end $$;

create or replace function private.libur(hari date) returns text
language sql stable security definer set search_path = public, private, pg_temp as $$ select nama from public.hari_libur where tanggal = hari $$;

create or replace function private.pada(d date, jam text) returns timestamptz
language sql stable as $$ select (d::text || ' ' || jam)::timestamp at time zone 'Asia/Jakarta' $$;

-- Izin dan sakit harian berlaku untuk semua sesi pelajaran pada hari itu.
create or replace function private.terapkan_izin(p_sesi text) returns void
language sql security definer set search_path = public, private, pg_temp as $$
  insert into public.absensi(id, id_sesi, id_siswa, status_absensi, dicatat_oleh, keterangan, dari_gerbang)
  select s.id || '_' || h.id_siswa, s.id, h.id_siswa, h.status_absensi, 'admin', h.keterangan, true
  from public.sesi_absensi s join public.absensi_harian h on h.tanggal = s.tanggal
    join public.siswa w on w.id = h.id_siswa and w.id_kelas = s.id_kelas and w.status_siswa = 'aktif'
  where s.id = p_sesi and s.status_sesi = 'aktif' and h.status_absensi in ('izin','sakit')
  on conflict (id_sesi, id_siswa) do nothing $$;

-- Menyamakan absensi pelajaran yang berasal dari gerbang dengan catatan gerbang terbaru.
-- Tanpa status, izinnya batal: sesi yang masih aktif dikosongkan, sesi yang ditutup kembali menjadi Alpa otomatis.
create or replace function private.ubah_izin_gerbang(akun public.users, w public.siswa, hari date, v_status text, catatan text) returns integer
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare terbuka integer := 0; tertutup integer;
begin
  if v_status is null then
    delete from public.absensi a using public.sesi_absensi x where x.id = a.id_sesi and x.tanggal = hari and x.status_sesi = 'aktif'
      and a.id_siswa = w.id and a.dari_gerbang;
    get diagnostics terbuka = row_count;
  else
    update public.absensi a set status_absensi = v_status, keterangan = catatan from public.sesi_absensi x
      where x.id = a.id_sesi and x.tanggal = hari and x.status_sesi = 'aktif' and a.id_siswa = w.id and a.dari_gerbang;
  end if;
  with lama as (
    select a.id, a.status_absensi from public.absensi a join public.sesi_absensi x on x.id = a.id_sesi
    where x.tanggal = hari and x.status_sesi = 'ditutup' and a.id_siswa = w.id and a.dari_gerbang
      and (a.status_absensi, a.keterangan) is distinct from (v_status, catatan)
  ), ubah as (
    update public.absensi a set status_absensi = coalesce(v_status, 'alpa'), keterangan = case when v_status is null then '' else catatan end,
      dicatat_oleh = case when v_status is null then 'sistem' else 'admin' end, dari_gerbang = v_status is not null
    from lama where lama.id = a.id
  ), riwayat as (
    insert into private.koreksi_absensi(id_absensi, uid, nama, dari, ke, alasan)
    select id, akun.uid, akun.nama, status_absensi, coalesce(v_status, 'alpa'), coalesce(case when v_status is not null then catatan end, 'Izin gerbang dibatalkan') from lama
  )
  select count(*) into tertutup from lama;
  if v_status is null and terbuka + tertutup > 0 then
    perform private.beri_tahu(w.uid, 'Izin dibatalkan', 'Izin pada ' || terbuka + tertutup || ' pelajaran tanggal '
      || to_char(hari, 'DD/MM/YYYY') || ' dibatalkan.');
  end if;
  return case when v_status is null then terbuka + tertutup else 0 end;
end $$;

-- Menolak bila gerbang sedang tutup.
create or replace function private.periksa_gerbang(p_jenis text) returns public.pengaturan_gerbang
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare p public.pengaturan_gerbang; hari date := private.hari_ini(); mulai text; tutup text;
begin
  if p_jenis is null or p_jenis not in ('datang','pulang') then
    perform private.gagal('invalid-argument', 'QR gerbang tidak valid.');
  end if;
  select * into p from public.pengaturan_gerbang;
  if not (extract(dow from hari)::smallint = any(p.hari_aktif)) then
    perform private.gagal('failed-precondition', 'Hari ini bukan hari sekolah.');
  end if;
  if private.libur(hari) is not null then perform private.gagal('failed-precondition', 'Hari ini libur: ' || private.libur(hari) || '.'); end if;
  mulai := case p_jenis when 'datang' then p.datang_mulai else p.pulang_mulai end;
  tutup := case p_jenis when 'datang' then p.datang_tutup else p.pulang_tutup end;
  if now() < private.pada(hari, mulai) or now() >= private.pada(hari, tutup) then
    perform private.gagal('failed-precondition', 'Absen ' || p_jenis || ' hanya dibuka pukul ' ||
      replace(mulai, ':', '.') || '–' || replace(tutup, ':', '.') || ' WIB.');
  end if;
  return p;
end $$;

-- QR gerbang berganti tiap 5 detik. Token lama masih diterima 2 detik.
create or replace function public."tokenGerbang"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin'); v_jenis text := data ->> 'jenis';
  p public.pengaturan_gerbang := private.periksa_gerbang(v_jenis); r private.gerbang_rahasia; baru text;
begin
  perform pg_advisory_xact_lock(hashtext('sia_gerbang_' || v_jenis));
  select * into r from private.gerbang_rahasia where jenis = v_jenis;
  if r.diputar + interval '5 seconds' > now() then
    return jsonb_build_object('token', r.token, 'refreshAfterMs',
      ceil(extract(epoch from r.diputar + interval '5 seconds' - now()) * 1000)::integer);
  end if;
  baru := private.acak();
  insert into private.gerbang_rahasia(jenis, token, diputar) values (v_jenis, baru, now())
  on conflict (jenis) do update set token = baru, diputar = now(), token_lama = r.token,
    token_lama_sampai = least(now() + interval '2 seconds', r.diputar + interval '7 seconds');
  return jsonb_build_object('token', baru, 'refreshAfterMs', 5000);
end $$;

create or replace function public."pindaiGerbang"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('siswa'); w public.siswa := private.siswa_aktif(akun.uid);
  v_jenis text := data ->> 'gerbang'; kode text := private.teks(data, 'token', 'Kode QR'); hari date := private.hari_ini();
  p public.pengaturan_gerbang := private.periksa_gerbang(v_jenis); h public.absensi_harian; telat integer;
begin
  perform pg_advisory_xact_lock(hashtext('sia_harian_' || w.id));
  select * into h from public.absensi_harian where tanggal = hari and id_siswa = w.id;
  -- Diperiksa sebelum token agar kiriman ulang saat jaringan putus tetap mendapat jawaban yang benar.
  if v_jenis = 'datang' and h.jam_datang is not null then
    perform private.gagal('already-exists', 'Anda sudah absen datang hari ini.',
      jsonb_build_object('status', h.status_absensi, 'stamp', private.ms(h.jam_datang)));
  elsif v_jenis = 'pulang' and h.jam_pulang is not null then
    perform private.gagal('already-exists', 'Anda sudah absen pulang hari ini.', jsonb_build_object('stamp', private.ms(h.jam_pulang)));
  end if;
  if not exists (select 1 from private.gerbang_rahasia where jenis = v_jenis and (
      (token = kode and diputar + interval '7 seconds' > now()) or (token_lama = kode and token_lama_sampai > now()))) then
    perform private.gagal('invalid-argument', 'QR sudah berganti. Pindai lagi QR di gerbang.');
  end if;
  if v_jenis = 'datang' then
    if h.id is not null then
      perform private.gagal('failed-precondition', 'Hari ini Anda tercatat ' || initcap(h.status_absensi) || '. Hubungi admin.');
    end if;
    telat := greatest(0, floor(extract(epoch from now() - private.pada(hari, p.datang_batas)) / 60))::integer;
    insert into public.absensi_harian(id, tanggal, id_siswa, id_kelas, status_absensi, jam_datang, menit_terlambat, dicatat_oleh)
    values (hari::text || '_' || w.id, hari, w.id, w.id_kelas, case when telat > 0 then 'terlambat' else 'hadir' end, now(), telat, 'siswa')
    returning * into h;
  else
    if h.jam_datang is null then
      perform private.gagal('failed-precondition', 'Anda belum absen datang hari ini. Hubungi admin.');
    end if;
    update public.absensi_harian set jam_pulang = now() where id = h.id returning * into h;
  end if;
  return jsonb_build_object('gerbang', v_jenis, 'status', h.status_absensi, 'menit_terlambat', h.menit_terlambat, 'waktu', private.ms(now()));
end $$;

create or replace function public."gerbangSaya"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('siswa'); w public.siswa := private.siswa_saya(akun.uid);
begin
  return jsonb_build_object('pengaturan', (select to_jsonb(p) - 'id' from public.pengaturan_gerbang p),
    'hari_ini', (select jsonb_build_object('status_absensi', h.status_absensi, 'jam_datang', private.ms(h.jam_datang),
        'jam_pulang', private.ms(h.jam_pulang), 'menit_terlambat', h.menit_terlambat, 'keterangan', h.keterangan)
      from public.absensi_harian h where h.tanggal = private.hari_ini() and h.id_siswa = w.id));
end $$;

-- Satu tanggal menampilkan semua siswa. Rentang tanggal hanya memuat siswa yang tercatat.
-- Guru hanya melihat kelas walinya.
create or replace function public."rekapGerbang"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin','kepala_sekolah','guru'); kelas_id text := private.kunci(data, 'kelas', false);
  dari date := private.tanggal(coalesce(data ->> 'dari', private.hari_ini()::text), 'Tanggal awal');
  sampai date := private.tanggal(coalesce(data ->> 'sampai', dari::text), 'Tanggal akhir');
  -- Ringkasan menghitung per siswa di server, jadi rentangnya boleh sampai satu tahun.
  ringkas boolean := coalesce(data ->> 'ringkas', '') = 'true';
  batas integer := case when ringkas then 366 else 31 end;
begin
  if sampai < dari or sampai - dari > batas then
    perform private.gagal('invalid-argument', case when ringkas then 'Pilih rentang paling lama satu tahun.' else 'Pilih rentang paling lama 31 hari.' end);
  end if;
  if akun.role = 'guru' then
    kelas_id := (private.guru_saya(akun.uid)).wali_kelas_id_kelas;
    if kelas_id is null then perform private.gagal('permission-denied', 'Rekap gerbang hanya untuk wali kelas.'); end if;
  end if;
  if ringkas then
    return jsonb_build_object('rows', coalesce((
      select jsonb_agg(to_jsonb(r) order by r.kelas, r.siswa, r.id_siswa) from (
        select w.id as id_siswa, w.nama_siswa as siswa, w.nisn, k.id as id_kelas, k.nama_kelas as kelas,
          count(*) filter (where h.status_absensi = 'hadir') as hadir, count(*) filter (where h.status_absensi = 'terlambat') as terlambat,
          count(*) filter (where h.status_absensi = 'izin') as izin, count(*) filter (where h.status_absensi = 'sakit') as sakit,
          count(*) filter (where h.status_absensi = 'alpa') as alpa, coalesce(sum(h.menit_terlambat), 0) as menit_terlambat,
          count(*) filter (where h.jam_datang is not null and h.jam_pulang is null) as tanpa_pulang
        from public.siswa w left join public.absensi_harian h on h.id_siswa = w.id and h.tanggal between dari and sampai
          join public.kelas k on k.id = coalesce(h.id_kelas, w.id_kelas)
        where (kelas_id is null or k.id = kelas_id) and (h.id is not null or w.status_siswa = 'aktif')
        group by w.id, k.id) r), '[]'));
  end if;
  return jsonb_build_object('pengaturan', (select to_jsonb(p) - 'id' from public.pengaturan_gerbang p),
    'hari_ini', private.hari_ini(), 'libur', case when dari = sampai then private.libur(dari) end, 'rows', coalesce((
      select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('tanggal', coalesce(h.tanggal, dari), 'id_siswa', w.id, 'siswa', w.nama_siswa,
        'nisn', w.nisn, 'id_kelas', k.id, 'kelas', k.nama_kelas, 'status_absensi', h.status_absensi, 'jam_datang', private.ms(h.jam_datang),
        'jam_pulang', private.ms(h.jam_pulang), 'menit_terlambat', h.menit_terlambat, 'keterangan', h.keterangan))
        order by h.tanggal, k.nama_kelas, w.nama_siswa)
      from public.siswa w left join public.absensi_harian h on h.id_siswa = w.id and h.tanggal between dari and sampai
        join public.kelas k on k.id = coalesce(h.id_kelas, w.id_kelas)
      where (kelas_id is null or k.id = kelas_id) and (h.id is not null or (dari = sampai and w.status_siswa = 'aktif'))), '[]'));
end $$;

-- Catatan admin: siswa tanpa HP, izin, sakit, pulang lebih awal, atau koreksi.
create or replace function public."simpanGerbang"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin'); w public.siswa; h public.absensi_harian; p public.pengaturan_gerbang;
  v_status text := data ->> 'status'; hari date := private.tanggal(data ->> 'tanggal', 'Tanggal');
  datang text := private.teks(data, 'jam_datang', 'Jam datang', false); pulang text := private.teks(data, 'jam_pulang', 'Jam pulang', false);
  catatan text := coalesce(private.teks(data, 'keterangan', 'Keterangan', false), '');
  t_datang timestamptz; t_pulang timestamptz; telat integer := 0; s record; diubah integer := 0; dibatalkan integer;
begin
  select * into w from public.siswa where id = private.kunci(data, 'id_siswa');
  if w.id is null then perform private.gagal('not-found', 'Siswa tidak ditemukan.'); end if;
  -- Hanya izin dan sakit yang boleh dicatat lebih dulu.
  if hari > private.hari_ini() + 31 or (hari > private.hari_ini() and coalesce(v_status, '') not in ('izin','sakit','belum')) then
    perform private.gagal('invalid-argument', 'Tanggal belum tiba.');
  end if;
  if v_status is null or v_status not in ('datang','izin','sakit','alpa','belum') then
    perform private.gagal('invalid-argument', 'Pilih status kehadiran.');
  end if;
  perform pg_advisory_xact_lock(hashtext('sia_harian_' || w.id));
  -- Baris sesi dikunci agar tidak bersamaan dengan penutupan sesi. Siswa bisa sudah pindah kelas.
  perform 1 from public.sesi_absensi x where x.tanggal = hari and (x.id_kelas = w.id_kelas
    or exists (select 1 from public.absensi a where a.id_sesi = x.id and a.id_siswa = w.id and a.dari_gerbang)) order by x.id for update;
  if v_status = 'belum' then
    delete from public.absensi_harian where tanggal = hari and id_siswa = w.id;
    return jsonb_build_object('ok', true, 'sesi_diubah', 0, 'sesi_dibatalkan', private.ubah_izin_gerbang(akun, w, hari, null, ''));
  end if;
  select * into p from public.pengaturan_gerbang;
  select * into h from public.absensi_harian where tanggal = hari and id_siswa = w.id;
  if w.status_siswa <> 'aktif' and h.id is null then
    perform private.gagal('failed-precondition', 'Siswa ini sudah ' || w.status_siswa || '.');
  end if;
  if v_status = 'datang' then
    if coalesce(datang, '') !~ '^([01]\d|2[0-3]):[0-5]\d$' or coalesce(pulang, '00:00') !~ '^([01]\d|2[0-3]):[0-5]\d$' then
      perform private.gagal('invalid-argument', 'Isi jam dengan format 07:00.');
    end if;
    -- Detik asli dari pindaian dipertahankan bila menitnya tidak diubah.
    t_datang := private.pada(hari, datang); t_pulang := private.pada(hari, pulang);
    if date_trunc('minute', h.jam_datang) = t_datang then t_datang := h.jam_datang; end if;
    if date_trunc('minute', h.jam_pulang) = t_pulang then t_pulang := h.jam_pulang; end if;
    if t_datang > now() or t_pulang > now() then perform private.gagal('invalid-argument', 'Jam belum tiba.'); end if;
    if t_pulang < t_datang then perform private.gagal('invalid-argument', 'Jam pulang harus setelah jam datang.'); end if;
    if t_pulang < private.pada(hari, p.pulang_mulai) and catatan = '' then
      perform private.gagal('invalid-argument', 'Isi alasan pulang lebih awal pada keterangan.');
    end if;
    telat := greatest(0, floor(extract(epoch from t_datang - private.pada(hari, p.datang_batas)) / 60))::integer;
    v_status := case when telat > 0 then 'terlambat' else 'hadir' end;
  elsif v_status in ('izin','sakit') and catatan = '' then
    perform private.gagal('invalid-argument', 'Isi keterangan izin atau sakit.');
  end if;
  insert into public.absensi_harian(id, tanggal, id_siswa, id_kelas, status_absensi, jam_datang, jam_pulang, menit_terlambat, dicatat_oleh, keterangan)
  values (hari::text || '_' || w.id, hari, w.id, w.id_kelas, v_status, t_datang, t_pulang, telat, 'admin', catatan)
  on conflict (tanggal, id_siswa) do update set status_absensi = excluded.status_absensi, jam_datang = excluded.jam_datang,
    jam_pulang = excluded.jam_pulang, menit_terlambat = excluded.menit_terlambat, dicatat_oleh = 'admin', keterangan = excluded.keterangan;
  dibatalkan := private.ubah_izin_gerbang(akun, w, hari, case when v_status in ('izin','sakit') then v_status end, catatan);
  for s in select id from public.sesi_absensi where tanggal = hari and id_kelas = w.id_kelas order by id loop
    perform private.terapkan_izin(s.id);
  end loop;
  -- Alpa otomatis pada sesi yang sudah ditutup ikut menjadi izin atau sakit. Alpa dari guru tidak diubah.
  if v_status in ('izin','sakit') then
    with ubah as (
      update public.absensi a set status_absensi = v_status, dicatat_oleh = 'admin', keterangan = catatan, dari_gerbang = true
      from public.sesi_absensi x where x.id = a.id_sesi and x.tanggal = hari and x.status_sesi = 'ditutup'
        and a.id_siswa = w.id and a.status_absensi = 'alpa' and a.dicatat_oleh = 'sistem' returning a.id
    ), riwayat as (
      insert into private.koreksi_absensi(id_absensi, uid, nama, dari, ke, alasan)
      select id, akun.uid, akun.nama, 'alpa', v_status, catatan from ubah
    )
    select count(*) into diubah from ubah;
    if diubah > 0 then
      perform private.beri_tahu(w.uid, 'Absensi diperbarui', 'Alpa pada ' || diubah || ' pelajaran tanggal '
        || to_char(hari, 'DD/MM/YYYY') || ' menjadi ' || initcap(v_status) || '.');
    end if;
  end if;
  return jsonb_build_object('ok', true, 'sesi_diubah', diubah, 'sesi_dibatalkan', dibatalkan);
end $$;

-- Izin atau sakit beberapa hari sekaligus, atau pembatalannya dengan status "belum". Hari libur dan hari
-- di luar hari sekolah dilewati. Setelah hari pertama, hari yang siswanya sudah tercatat datang tidak ditimpa.
create or replace function public."simpanIzin"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin'); v_siswa text := private.kunci(data, 'id_siswa'); v_status text := data ->> 'status';
  dari date := private.tanggal(data ->> 'dari', 'Tanggal awal'); sampai date := private.tanggal(data ->> 'sampai', 'Tanggal akhir');
  hari date; ada text; hasil jsonb; dicatat integer := 0; dilewati integer := 0; diubah integer := 0; dibatalkan integer := 0;
begin
  if v_status is null or v_status not in ('izin','sakit','belum') then perform private.gagal('invalid-argument', 'Pilih Izin atau Sakit.'); end if;
  if sampai < dari or sampai - dari > 30 then perform private.gagal('invalid-argument', 'Pilih rentang izin paling lama 31 hari.'); end if;
  if v_status <> 'belum' then perform private.teks(data, 'keterangan', 'Keterangan izin atau sakit'); end if;
  for hari in select dari + i from generate_series(0, sampai - dari) i
      where private.libur(dari + i) is null and extract(dow from dari + i)::smallint in (select unnest(hari_aktif) from public.pengaturan_gerbang) order by i loop
    select status_absensi into ada from public.absensi_harian where tanggal = hari and id_siswa = v_siswa;
    if v_status = 'belum' and coalesce(ada, '') not in ('izin','sakit') then continue; end if;
    if hari > dari and ada in ('hadir','terlambat') then dilewati := dilewati + 1; continue; end if;
    hasil := public."simpanGerbang"(jsonb_build_object('id_siswa', v_siswa, 'tanggal', hari, 'status', v_status, 'keterangan', data -> 'keterangan'));
    dicatat := dicatat + 1;
    diubah := diubah + (hasil ->> 'sesi_diubah')::integer; dibatalkan := dibatalkan + (hasil ->> 'sesi_dibatalkan')::integer;
  end loop;
  if dicatat = 0 then
    perform private.gagal('failed-precondition', case when v_status = 'belum' then 'Tidak ada izin pada rentang ini.' else 'Tidak ada hari sekolah pada rentang ini.' end);
  end if;
  perform private.beri_tahu((select uid from public.siswa where id = v_siswa), case when v_status = 'belum' then 'Izin dibatalkan' else initcap(v_status) || ' dicatat' end,
    to_char(dari, 'DD/MM/YYYY') || case when sampai > dari then ' sampai ' || to_char(sampai, 'DD/MM/YYYY') else '' end || '.');
  return jsonb_build_object('hari', dicatat, 'dilewati', dilewati, 'sesi_diubah', diubah, 'sesi_dibatalkan', dibatalkan);
end $$;

-- Izin untuk hari yang belum tiba mengikuti kelas terbaru, dan gugur bila siswa tidak aktif lagi.
create or replace function private.sesuaikan_izin_mendatang() returns trigger
language plpgsql security definer set search_path = public, private, pg_temp as $$
begin
  if new.status_siswa <> 'aktif' then
    delete from public.absensi_harian where id_siswa = new.id and tanggal > private.hari_ini();
  else
    update public.absensi_harian set id_kelas = new.id_kelas where id_siswa = new.id and tanggal > private.hari_ini();
  end if;
  return null;
end $$;
drop trigger if exists siswa_izin_mendatang on public.siswa;
create trigger siswa_izin_mendatang after update of id_kelas, status_siswa on public.siswa for each row
  when (old.id_kelas is distinct from new.id_kelas or old.status_siswa is distinct from new.status_siswa)
  execute function private.sesuaikan_izin_mendatang();

create or replace function public."tandaiAlpaGerbang"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin'); hari date := private.tanggal(data ->> 'tanggal', 'Tanggal');
  p public.pengaturan_gerbang; jumlah integer;
begin
  select * into p from public.pengaturan_gerbang;
  if not (extract(dow from hari)::smallint = any(p.hari_aktif)) then
    perform private.gagal('failed-precondition', 'Tanggal ini bukan hari sekolah.');
  end if;
  if private.libur(hari) is not null then perform private.gagal('failed-precondition', 'Tanggal ini libur: ' || private.libur(hari) || '.'); end if;
  if now() < private.pada(hari, p.datang_tutup) then
    perform private.gagal('failed-precondition', 'Absen datang belum ditutup.');
  end if;
  insert into public.absensi_harian(id, tanggal, id_siswa, id_kelas, status_absensi, dicatat_oleh)
  select hari::text || '_' || id, hari, id, id_kelas, 'alpa', 'admin' from public.siswa where status_siswa = 'aktif'
  on conflict (tanggal, id_siswa) do nothing;
  get diagnostics jumlah = row_count;
  return jsonb_build_object('alpa', jumlah);
end $$;

create or replace function public."simpanPengaturanGerbang"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin'); jam text[]; j text; hari smallint[];
begin
  jam := array[data ->> 'datang_mulai', data ->> 'datang_batas', data ->> 'datang_tutup', data ->> 'pulang_mulai', data ->> 'pulang_tutup'];
  foreach j in array jam loop
    if coalesce(j, '') !~ '^([01]\d|2[0-3]):[0-5]\d$' then perform private.gagal('invalid-argument', 'Isi semua jam dengan format 07:00.'); end if;
  end loop;
  if not (jam[1] < jam[2] and jam[2] <= jam[3] and jam[3] <= jam[4] and jam[4] < jam[5]) then
    perform private.gagal('invalid-argument', 'Urutan jam belum benar. Periksa jam datang dan pulang.');
  end if;
  if coalesce(jsonb_typeof(data -> 'hari_aktif'), '') <> 'array' or (data -> 'hari_aktif')::text !~ '^\[[0-6](, [0-6]){0,6}\]$' then
    perform private.gagal('invalid-argument', 'Pilih hari sekolah.');
  end if;
  select array_agg(distinct x::smallint order by x::smallint) into hari from jsonb_array_elements_text(data -> 'hari_aktif') x;
  update public.pengaturan_gerbang set datang_mulai = jam[1], datang_batas = jam[2], datang_tutup = jam[3],
    pulang_mulai = jam[4], pulang_tutup = jam[5], hari_aktif = hari where id;
  return '{"ok":true}';
end $$;

-- Tanggal berurutan dengan nama yang sama ditampilkan sebagai satu rentang.
create or replace function public."hariLibur"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
begin
  perform private.masuk('admin');
  return jsonb_build_object('rows', coalesce((select jsonb_agg(jsonb_build_object('dari', dari, 'sampai', sampai, 'nama', nama) order by dari desc)
    from (select min(tanggal) as dari, max(tanggal) as sampai, nama
      from (select tanggal, nama, tanggal - row_number() over (partition by nama order by tanggal)::integer as deret from public.hari_libur) x
      group by nama, deret) y), '[]'));
end $$;

-- Mengembalikan jumlah Alpa gerbang yang telanjur ada. Alpa itu hanya dihapus bila diminta.
create or replace function public."simpanLibur"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin'); v_nama text := private.teks(data, 'nama', 'Nama libur');
  dari date := private.tanggal(data ->> 'dari', 'Tanggal awal'); sampai date := private.tanggal(coalesce(data ->> 'sampai', data ->> 'dari'), 'Tanggal akhir');
  jumlah integer; dihapus integer := 0;
begin
  if length(v_nama) > 80 then perform private.gagal('invalid-argument', 'Nama libur paling panjang 80 huruf.'); end if;
  if sampai < dari or sampai - dari > 61 then perform private.gagal('invalid-argument', 'Pilih rentang libur paling lama 62 hari.'); end if;
  insert into public.hari_libur(tanggal, nama) select dari + i, v_nama from generate_series(0, sampai - dari) i
  on conflict (tanggal) do update set nama = excluded.nama;
  -- Izin yang dicatat lebih dulu tidak diperlukan pada hari libur.
  delete from public.absensi_harian where tanggal between dari and sampai and tanggal > private.hari_ini();
  if data ->> 'hapus_alpa' = 'true' then
    delete from public.absensi_harian where tanggal between dari and sampai and status_absensi = 'alpa';
    get diagnostics dihapus = row_count;
  end if;
  select count(*) into jumlah from public.absensi_harian where tanggal between dari and sampai and status_absensi = 'alpa';
  return jsonb_build_object('alpa', jumlah, 'dihapus', dihapus);
end $$;

create or replace function public."hapusLibur"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('admin');
  dari date := private.tanggal(data ->> 'dari', 'Tanggal awal'); sampai date := private.tanggal(data ->> 'sampai', 'Tanggal akhir'); jumlah integer;
begin
  delete from public.hari_libur where tanggal between dari and sampai;
  get diagnostics jumlah = row_count;
  return jsonb_build_object('jumlah', jumlah);
end $$;

-- Jadwal satu tanggal beserta sesinya. Sesi yang jadwalnya sudah dihapus dicocokkan lewat kelas, guru,
-- mapel, dan jam, karena jadwal yang diimpor ulang mendapat ID baru. Pada hari libur hanya sesi yang ada yang tampil.
drop function if exists private.pantau(date);
create or replace function private.pantau(hari_ini date) returns table(id_sesi text, id_jadwal text, id_kelas text, id_guru text, id_mapel text, mulai text, selesai text, status text)
language sql stable security definer set search_path = public, private, pg_temp as $$
  with x as (
    select s.*, s.status_sesi = 'aktif' and s.jam_ditutup > now() as jalan from public.sesi_absensi s where s.tanggal = hari_ini
  ), j as (
    select j.*, (select x.id from x where x.id = j.id || '_' || hari_ini::text or (x.id_jadwal is null and x.id_kelas = j.id_kelas and x.id_guru = j.id_guru and x.id_mapel = j.id_mapel
        and x.jam_dibuka >= private.pada(hari_ini, j.jam_mulai) and x.jam_dibuka < private.pada(hari_ini, j.jam_selesai))
        order by x.id = j.id || '_' || hari_ini::text desc, x.jam_dibuka limit 1) as sesi
    from public.jadwal j where case when j.tanggal_jadwal is null then j.hari = extract(dow from hari_ini) else j.tanggal_jadwal = hari_ini end
  )
  select j.sesi, j.id, j.id_kelas, j.id_guru, j.id_mapel, j.jam_mulai, j.jam_selesai, case when x.id is not null then case when x.jalan then 'berjalan' else 'selesai' end
      when now() >= private.pada(hari_ini, j.jam_selesai) then 'kosong' when now() >= private.pada(hari_ini, j.jam_mulai) then 'belum_dibuka' else 'nanti' end
    from j left join x on x.id = j.sesi where x.id is not null or private.libur(hari_ini) is null
  union all
  select x.id, x.id_jadwal, x.id_kelas, x.id_guru, x.id_mapel, to_char(x.jam_dibuka at time zone 'Asia/Jakarta', 'HH24:MI'),
      to_char(x.jam_ditutup at time zone 'Asia/Jakarta', 'HH24:MI'), case when x.jalan then 'berjalan' else 'selesai' end
    from x where x.id not in (select sesi from j where sesi is not null) $$;

create or replace function public."pantauSesi"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare hari date;
begin
  perform private.masuk('admin','kepala_sekolah');
  hari := private.tanggal(coalesce(data ->> 'tanggal', private.hari_ini()::text), 'Tanggal');
  if hari > private.hari_ini() or hari < private.hari_ini() - 31 then
    perform private.gagal('invalid-argument', 'Pilih tanggal dalam 31 hari terakhir.');
  end if;
  return jsonb_build_object('libur', private.libur(hari), 'rows', coalesce((
    select jsonb_agg(jsonb_build_object('id_sesi', p.id_sesi, 'id_jadwal', p.id_jadwal, 'tanggal', hari, 'kelas', k.nama_kelas, 'mapel', m.nama_mapel, 'guru', g.nama_guru, 'jam_mulai', p.mulai,
        'jam_selesai', p.selesai, 'status', p.status, 'hadir', a.hadir, 'jumlah', a.jumlah) order by p.mulai, k.nama_kelas, m.nama_mapel)
    from private.pantau(hari) p join public.kelas k on k.id = p.id_kelas join public.mata_pelajaran m on m.id = p.id_mapel join public.guru g on g.id = p.id_guru
      cross join lateral (select count(*) filter (where status_absensi in ('hadir','terlambat')) as hadir, count(*) as jumlah
        from public.absensi where absensi.id_sesi = p.id_sesi) a), '[]'));
end $$;

-- Pelajaran guru tanpa absensi yang masih bisa diisi susulan: 7 hari terakhir, terbaru lebih dulu.
create or replace function private.terlewat(p_guru text) returns jsonb
language sql stable security definer set search_path = public, private, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('id_jadwal', p.id_jadwal, 'tanggal', t.hari, 'kelas', k.nama_kelas, 'mapel', m.nama_mapel,
      'jam_mulai', p.mulai, 'jam_selesai', p.selesai) order by t.hari desc, p.mulai), '[]')
  from (select private.hari_ini() - i as hari from generate_series(0, 7) i) t cross join lateral private.pantau(t.hari) p
    join public.kelas k on k.id = p.id_kelas join public.mata_pelajaran m on m.id = p.id_mapel
  where p.id_guru = p_guru and p.status = 'kosong' $$;

-- Memeriksa hak dan keadaan pelajaran sebelum absensinya diisi susulan.
create or replace function private.jadwal_susulan(akun public.users, data jsonb) returns public.jadwal
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare j public.jadwal; hari date := private.tanggal(data ->> 'tanggal', 'Tanggal'); v_status text;
begin
  select * into j from public.jadwal where id = private.kunci(data, 'id_jadwal') for share;
  if j.id is null then perform private.gagal('not-found', 'Jadwal tidak ditemukan.'); end if;
  if akun.role = 'guru' and j.id_guru <> (private.guru_saya(akun.uid)).id then
    perform private.gagal('permission-denied', 'Jadwal ini bukan milik Anda.');
  end if;
  if hari > private.hari_ini() then perform private.gagal('invalid-argument', 'Tanggal belum tiba.'); end if;
  if hari < private.hari_ini() - 31 then perform private.gagal('failed-precondition', 'Batas absensi susulan 31 hari sudah lewat.'); end if;
  if akun.role = 'guru' and hari < private.hari_ini() - 7 then
    perform private.gagal('failed-precondition', 'Batas absensi susulan guru 7 hari sudah lewat. Hubungi admin.');
  end if;
  if private.libur(hari) is not null then perform private.gagal('failed-precondition', 'Tanggal ini libur: ' || private.libur(hari) || '.'); end if;
  select p.status into v_status from private.pantau(hari) p where p.id_jadwal = j.id;
  if v_status is null then perform private.gagal('failed-precondition', 'Jadwal ini tidak berlaku pada tanggal tersebut.');
  elsif v_status in ('berjalan','selesai') then perform private.gagal('already-exists', 'Absensi pelajaran ini sudah ada.');
  elsif v_status <> 'kosong' then perform private.gagal('failed-precondition', 'Jam pelajaran belum selesai. Buka absensi seperti biasa.');
  end if;
  return j;
end $$;

create or replace function public."siapkanSusulan"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare j public.jadwal := private.jadwal_susulan(private.masuk('guru','admin'), data); hari date := (data ->> 'tanggal')::date;
begin
  return (select jsonb_build_object('kelas', k.nama_kelas, 'mapel', m.nama_mapel, 'guru', g.nama_guru, 'rows', coalesce((
      select jsonb_agg(jsonb_build_object('id_siswa', w.id, 'siswa', w.nama_siswa, 'nisn', w.nisn, 'jam_datang', private.ms(h.jam_datang),
        'status', case when h.status_absensi in ('izin','sakit') then h.status_absensi end,
        'keterangan', case when h.status_absensi in ('izin','sakit') then h.keterangan end) order by w.nama_siswa, w.id)
      from public.siswa w left join public.absensi_harian h on h.id_siswa = w.id and h.tanggal = hari
      where w.id_kelas = j.id_kelas and w.status_siswa = 'aktif'), '[]'))
    from public.kelas k, public.mata_pelajaran m, public.guru g where k.id = j.id_kelas and m.id = j.id_mapel and g.id = j.id_guru);
end $$;

-- Membuat sesi yang langsung ditutup. Semua siswa aktif harus terisi, jadi tidak ada Alpa otomatis.
create or replace function public."simpanSusulan"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare akun public.users := private.masuk('guru','admin'); j public.jadwal; hari date; v_id text; r jsonb; terkirim text[]; seharusnya text[];
begin
  if coalesce(jsonb_typeof(data -> 'rows'), '') <> 'array' or jsonb_array_length(data -> 'rows') not between 1 and 500 then
    perform private.gagal('invalid-argument', 'Isi absensi siswa lebih dulu.');
  end if;
  j := private.jadwal_susulan(akun, data);
  hari := (data ->> 'tanggal')::date;
  for r in select value from jsonb_array_elements(data -> 'rows') loop
    if coalesce(r ->> 'status', '') not in ('hadir','terlambat','izin','sakit','alpa') then
      perform private.gagal('invalid-argument', 'Status absensi tidak valid.');
    end if;
    perform private.teks(r, 'keterangan', 'Keterangan izin atau sakit', r ->> 'status' in ('izin','sakit'));
  end loop;
  select array_agg(e ->> 'id_siswa' order by e ->> 'id_siswa') into terkirim from jsonb_array_elements(data -> 'rows') e;
  select array_agg(id order by id) into seharusnya from public.siswa where id_kelas = j.id_kelas and status_siswa = 'aktif';
  if terkirim is distinct from seharusnya then
    perform private.gagal('failed-precondition', 'Daftar siswa kelas ini sudah berubah. Buka ulang lalu isi lagi.');
  end if;
  v_id := j.id || '_' || hari::text;
  insert into public.sesi_absensi(id, id_jadwal, id_kelas, id_guru, id_mapel, tanggal, jam_dibuka, jam_ditutup, batas_tepat_waktu,
    status_sesi, mode_absensi, ditutup_pada, susulan_oleh)
  values (v_id, j.id, j.id_kelas, j.id_guru, j.id_mapel, hari, private.pada(hari, j.jam_mulai), private.pada(hari, j.jam_selesai),
    private.pada(hari, j.jam_selesai), 'ditutup', 'manual', now(), akun.nama)
  on conflict (id) do nothing;
  if not found then perform private.gagal('already-exists', 'Absensi pelajaran ini sudah ada.'); end if;
  -- Izin yang sama dengan catatan gerbang tetap mengikuti gerbang bila nanti diubah.
  insert into public.absensi(id, id_sesi, id_siswa, status_absensi, jam_absen, dicatat_oleh, keterangan, dikunci, dari_gerbang)
  select v_id || '_' || (e ->> 'id_siswa'), v_id, e ->> 'id_siswa', e ->> 'status', private.pada(hari, j.jam_mulai), akun.role,
    coalesce(btrim(e ->> 'keterangan'), ''), true, e ->> 'status' in ('izin','sakit') and exists (select 1 from public.absensi_harian h
      where h.tanggal = hari and h.id_siswa = e ->> 'id_siswa' and h.status_absensi = e ->> 'status' and h.keterangan = btrim(e ->> 'keterangan'))
  from jsonb_array_elements(data -> 'rows') e;
  insert into public.notifikasi(uid_penerima, judul, isi)
  select s.uid, 'Anda dicatat Alpa', (select nama_mapel from public.mata_pelajaran where id = j.id_mapel) || ' ' || to_char(hari, 'DD/MM/YYYY') || ' (absensi susulan).'
  from public.absensi a join public.siswa s on s.id = a.id_siswa where a.id_sesi = v_id and a.status_absensi = 'alpa' and s.uid is not null;
  if akun.role = 'admin' then
    perform private.beri_tahu((select uid from public.guru where id = j.id_guru), 'Absensi susulan diisi admin',
      (select nama_mapel from public.mata_pelajaran where id = j.id_mapel) || ' ' || (select nama_kelas from public.kelas where id = j.id_kelas)
      || ' ' || to_char(hari, 'DD/MM/YYYY') || '.');
  end if;
  return jsonb_build_object('id_sesi', v_id);
end $$;

-- ========================================================== Cadangan data
-- Urutan pemulihan: tabel yang dirujuk lebih dulu. Token QR dan notifikasi tidak dicadangkan.
create or replace function private.tabel_cadangan(p_nama text, out skema text, out kunci text, out tipe text) returns record
language plpgsql immutable set search_path = pg_temp as $$
begin
  select t.skema, t.kunci, t.tipe into skema, kunci, tipe from (values
    ('users','public','uid','uuid'), ('kelas','public','id','text'), ('mata_pelajaran','public','id','text'),
    ('guru','public','id','text'), ('siswa','public','id','text'), ('jadwal','public','id','text'),
    ('sesi_absensi','public','id','text'), ('absensi','public','id','text'), ('koreksi_absensi','private','id','bigint'),
    ('pengaturan_gerbang','public','id','boolean'), ('absensi_harian','public','id','text'),
    ('hari_libur','public','tanggal','date')
  ) t(nama, skema, kunci, tipe) where t.nama = p_nama;
  if skema is null then perform private.gagal('invalid-argument', 'Tabel cadangan tidak dikenal.'); end if;
end $$;

create or replace function public."cadanganData"(data jsonb default '{}') returns jsonb
language plpgsql stable security definer set search_path = public, private, pg_temp as $$
declare t record; hasil jsonb; berikut text; n integer; batas constant integer := 5000;
begin
  perform private.masuk('admin');
  t := private.tabel_cadangan(data ->> 'tabel');
  execute format('select coalesce(jsonb_agg(to_jsonb(b) order by b.%2$I), ''[]''), count(*), (array_agg(b.%2$I::text order by b.%2$I desc))[1]
    from (select * from %1$I.%3$I where $1 is null or %2$I > $1::%4$s order by %2$I limit %5$s) b',
    t.skema, t.kunci, data ->> 'tabel', t.tipe, batas) into hasil, n, berikut using data ->> 'setelah';
  return jsonb_build_object('rows', hasil, 'next', case when n = batas then berikut end);
end $$;

-- Hanya untuk scripts/pulihkan-cadangan.mjs dengan kunci rahasia. Mengisi baris yang hilang,
-- tidak pernah menimpa. Akun login dibuat ulang dari aplikasi. Dengan "uji", hanya menghitung.
create or replace function public."pulihkanCadangan"(data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, private, pg_temp as $$
declare t record; v_tabel text := data ->> 'tabel'; isi jsonb := data -> 'rows'; kolom text; perintah text; hilang integer; masuk integer := 0; n integer; b jsonb;
begin
  t := private.tabel_cadangan(v_tabel);
  if v_tabel in ('users','pengaturan_gerbang') or coalesce(jsonb_typeof(isi), '') <> 'array' or jsonb_array_length(isi) not between 1 and 5000 then
    perform private.gagal('invalid-argument', 'Isi cadangan tidak valid.');
  end if;
  execute format('select count(*) from jsonb_array_elements($1) e where not exists (select 1 from %I.%I x where x.%I = (e ->> %L)::%s)',
    t.skema, v_tabel, t.kunci, t.kunci, t.tipe) into hilang using isi;
  if hilang = 0 or data ->> 'uji' = 'true' then return jsonb_build_object('hilang', hilang, 'pulih', 0); end if;
  -- Rujukan yang boleh kosong dilepas bila akun atau jadwalnya sudah tidak ada.
  if v_tabel in ('siswa','guru','koreksi_absensi') then
    select jsonb_agg(case when exists (select 1 from public.users where uid = (e ->> 'uid')::uuid) then e else e || '{"uid":null}' end) into isi from jsonb_array_elements(isi) e;
  elsif v_tabel = 'sesi_absensi' then
    select jsonb_agg(case when exists (select 1 from public.jadwal where id = e ->> 'id_jadwal') then e else e || '{"id_jadwal":null}' end) into isi from jsonb_array_elements(isi) e;
  end if;
  -- Kolom baru yang belum ada di cadangan lama memakai nilai bawaannya.
  select string_agg(quote_ident(column_name), ',' order by ordinal_position) into kolom from information_schema.columns
    where table_schema = t.skema and table_name = v_tabel and isi -> 0 ? column_name::text;
  perintah := format('insert into %1$I.%2$I (%3$s) overriding system value select %3$s from jsonb_populate_recordset(null::%1$I.%2$I, $1) on conflict do nothing',
    t.skema, v_tabel, kolom);
  begin
    execute perintah using isi;
    get diagnostics masuk = row_count;
  exception when foreign_key_violation then
    -- Sebagian induknya tidak ada: pulihkan satu per satu dan lewati yang tidak bisa.
    masuk := 0;
    for b in select value from jsonb_array_elements(isi) loop
      begin
        execute perintah using jsonb_build_array(b);
        get diagnostics n = row_count;
        masuk := masuk + n;
      exception when foreign_key_violation then null;
      end;
    end loop;
  end;
  if v_tabel = 'koreksi_absensi' then
    perform setval(pg_get_serial_sequence('private.koreksi_absensi', 'id'), (select max(id) from private.koreksi_absensi));
  end if;
  return jsonb_build_object('hilang', hilang, 'pulih', masuk);
end $$;

-- ============================================================ Hak panggil
-- Supabase memberi hak panggil otomatis pada fungsi baru, jadi dicabut dulu.
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as nama, n.nspname as skema, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private' or (n.nspname = 'public' and p.proname in ('profilSaya','notifikasiSaya','tandaiDibaca','dataMaster',
      'simpanMaster','hapusMaster','kosongkanJadwal','imporJadwal','imporGuru','statusSiswa','naikKelas','imporSiswa','jadwalSaya','buatSesi','sesiSaya','tokenSesi','tambahWaktuSesi','tutupSesi','daftarHadir',
      'validasiQr','konfirmasiAbsensi','simpanAbsensiManual','koreksiAbsensi','inputIzinSakit','bukaLampiran','rekapAbsensi','ringkasanAbsensi',
      'filterRekap','berandaData','pantauSesi','siapkanSusulan','simpanSusulan','daftarkanAkun','ubahStatusAkun','tokenGerbang','pindaiGerbang','gerbangSaya','rekapGerbang',
      'simpanGerbang','simpanIzin','tandaiAlpaGerbang','simpanPengaturanGerbang','hariLibur','simpanLibur','hapusLibur','cadanganData','pulihkanCadangan')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f.nama);
    if f.skema = 'public' and f.proname in ('daftarkanAkun','ubahStatusAkun','pulihkanCadangan') then
      execute format('grant execute on function %s to service_role', f.nama);
    elsif f.skema = 'public' or f.proname in ('kelola_lampiran','baca_lampiran','lampiran_dipakai') then
      execute format('grant execute on function %s to authenticated', f.nama);
    end if;
  end loop;
end $$;

-- ===================================================== Penyimpanan berkas
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('lampiran', 'lampiran', false, 2097152, array['application/pdf','image/png','image/jpeg'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "SIA unggah lampiran" on storage.objects;
create policy "SIA unggah lampiran" on storage.objects for insert to authenticated
  with check (bucket_id = 'lampiran' and private.kelola_lampiran(name, true));
drop policy if exists "SIA baca lampiran" on storage.objects;
create policy "SIA baca lampiran" on storage.objects for select to authenticated
  using (bucket_id = 'lampiran' and (private.baca_lampiran(name) or private.kelola_lampiran(name, false)));
drop policy if exists "SIA hapus lampiran" on storage.objects;
create policy "SIA hapus lampiran" on storage.objects for delete to authenticated
  using (bucket_id = 'lampiran' and private.kelola_lampiran(name, false) and not private.lampiran_dipakai(name));

-- ================================================ Penutupan sesi otomatis
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('sia-tutup-sesi', '*/2 * * * *', 'select private.tutup_kedaluwarsa()');
  else
    raise notice 'pg_cron tidak tersedia. Sesi ditutup saat guru atau siswa membuka aplikasi.';
  end if;
end $$;

notify pgrst, 'reload schema';
select 'Skema SIA MA Nurul Falah siap.' as hasil;
