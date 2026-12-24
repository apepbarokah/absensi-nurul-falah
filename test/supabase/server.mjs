// Server demo lokal: meniru bagian API Supabase yang dipakai aplikasi di atas
// PostgreSQL tertanam (PGlite). Skema dan Edge Function yang diuji adalah berkas
// asli di folder supabase/. Hanya untuk komputer pengembangan.
import { createHmac, randomBytes, randomUUID, scryptSync, timingSafeEqual } from 'node:crypto';
import { mkdirSync, readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { fileURLToPath } from 'node:url';
import { PGlite } from '@electric-sql/pglite';

const akar = new URL('../../', import.meta.url);
const rahasia = 'rahasia-demo-lokal';
const b64 = (nilai) => Buffer.from(nilai).toString('base64url');
function jwt(klaim) {
  const isi = b64('{"alg":"HS256","typ":"JWT"}') + '.' + b64(JSON.stringify(klaim));
  return isi + '.' + createHmac('sha256', rahasia).update(isi).digest('base64url');
}
function bacaJwt(token) {
  const [kepala, isi, tanda] = (token ?? '').split('.');
  const harus = createHmac('sha256', rahasia).update(kepala + '.' + isi).digest('base64url');
  if (!tanda || tanda.length !== harus.length || !timingSafeEqual(Buffer.from(tanda), Buffer.from(harus))) return null;
  const klaim = JSON.parse(Buffer.from(isi, 'base64url'));
  return klaim.exp > Date.now() / 1000 ? klaim : null;
}
const jauh = 4102444800;
export const kunciPublik = jwt({ role: 'anon', exp: jauh });
export const kunciServer = jwt({ role: 'service_role', exp: jauh });
// Kunci rahasia baru bukan JWT. Hanya sah pada header apikey.
const kunciRahasia = 'sb_secret_demo';
const hash = (sandi, garam = randomBytes(8).toString('hex')) => garam + ':' + scryptSync(sandi, garam, 32).toString('hex');
const cocok = (sandi, simpan) => hash(sandi, simpan.split(':')[0]) === simpan;

// Bagian bawaan Supabase yang dirujuk skema, termasuk hak bawaan yang longgar.
const dasar = `
  do $$ begin
    create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
  exception when duplicate_object then null; end $$;
  create schema if not exists auth; create schema if not exists storage;
  grant usage on schema public, auth, storage to anon, authenticated, service_role;
  alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
  alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
  create table if not exists auth.users (id uuid primary key, email text unique, sandi text, diblokir boolean default false,
    created_at timestamptz default now());
  create table if not exists auth.penyegar (token text primary key, uid uuid references auth.users on delete cascade);
  create or replace function auth.uid() returns uuid language sql stable as
    $$ select (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')::uuid $$;
  create table if not exists storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
  create table if not exists storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets,
    name text, isi bytea, tipe text, unique (bucket_id, name));
  alter table storage.objects enable row level security;
  grant all on storage.objects to authenticated, service_role;`;

export async function nyalakan({ port = 54321, folder } = {}) {
  if (folder) mkdirSync(folder, { recursive: true });
  const db = await PGlite.create(folder ? { dataDir: folder } : {});
  await db.exec(dasar);
  const sql = readFileSync(new URL('supabase/SETUP_SUPABASE.sql', akar), 'utf8');
  await db.exec(sql);

  const layanan = { db, sql, siap: false };
  const sebagai = (klaim, kerja) => db.transaction(async (tx) => {
    const role = ['authenticated', 'service_role'].includes(klaim?.role) ? klaim.role : 'anon';
    await tx.query("select set_config('request.jwt.claims', $1, true)", [JSON.stringify(klaim ?? {})]);
    await tx.exec('set local role ' + role);
    return kerja(tx);
  });
  const pengguna = (baris) => ({ id: baris.id, aud: 'authenticated', role: 'authenticated', email: baris.email,
    app_metadata: {}, user_metadata: {}, created_at: new Date(baris.created_at).toISOString() });
  async function sesi(baris) {
    const refresh_token = randomBytes(16).toString('hex');
    await db.query('insert into auth.penyegar values ($1, $2)', [refresh_token, baris.id]);
    const exp = Math.floor(Date.now() / 1000) + 3600;
    return { access_token: jwt({ sub: baris.id, role: 'authenticated', aud: 'authenticated', email: baris.email, exp }),
      token_type: 'bearer', expires_in: 3600, expires_at: exp, refresh_token, user: pengguna(baris) };
  }
  const satu = async (teks, nilai) => (await db.query(teks, nilai)).rows[0];

  const server = createServer(async (req, res) => {
    const kirim = (status, isi, tipe = 'application/json') => {
      res.writeHead(status, { 'Content-Type': tipe, 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*, authorization',
        'Access-Control-Allow-Methods': 'GET,POST,PUT,PATCH,DELETE,OPTIONS' });
      res.end(isi === undefined || status === 204 ? undefined : Buffer.isBuffer(isi) ? isi : JSON.stringify(isi));
    };
    try {
      if (req.method === 'OPTIONS') return kirim(204);
      const potongan = [];
      for await (const p of req) potongan.push(p);
      const mentah = Buffer.concat(potongan);
      const alamat = new URL(req.url, 'http://lokal');
      const jalur = decodeURIComponent(alamat.pathname);
      const token = req.headers.authorization?.replace(/^Bearer /i, '');
      const klaim = !token && req.headers.apikey === kunciRahasia ? { role: 'service_role' } : bacaJwt(token);
      const json = () => (mentah.length ? JSON.parse(mentah) : {});
      const salahAuth = (status, kode, pesan) => kirim(status, { code: status, error_code: kode, msg: pesan });

      if (jalur === '/') return kirim(layanan.siap ? 200 : 503, { demo: layanan.siap ? 'sia-nurul-falah' : 'menyiapkan' });
      if (jalur === '/auth/v1/token') {
        const isi = json();
        if (alamat.searchParams.get('grant_type') === 'refresh_token') {
          const baris = await satu(`with h as (delete from auth.penyegar where token = $1 returning uid)
            select u.* from auth.users u join h on h.uid = u.id where not diblokir`, [isi.refresh_token]);
          return baris ? kirim(200, await sesi(baris)) : salahAuth(400, 'refresh_token_not_found', 'Invalid Refresh Token');
        }
        const baris = await satu('select * from auth.users where email = lower($1)', [isi.email]);
        if (!baris || !cocok(isi.password, baris.sandi)) return salahAuth(400, 'invalid_credentials', 'Invalid login credentials');
        if (baris.diblokir) return salahAuth(400, 'user_banned', 'User is banned');
        return kirim(200, await sesi(baris));
      }
      if (jalur === '/auth/v1/logout') return kirim(204);
      if (jalur === '/auth/v1/user') {
        const baris = klaim?.sub && await satu('select * from auth.users where id = $1', [klaim.sub]);
        if (!baris) return salahAuth(401, 'bad_jwt', 'invalid JWT');
        const sandi = req.method === 'PUT' && json().password;
        if (sandi) {
          if (cocok(sandi, baris.sandi)) return salahAuth(422, 'same_password', 'New password should be different');
          await db.query('update auth.users set sandi = $2 where id = $1', [baris.id, hash(sandi)]);
        }
        return kirim(200, pengguna(baris));
      }
      if (jalur.startsWith('/auth/v1/admin/users')) {
        if (klaim?.role !== 'service_role') return salahAuth(403, 'not_admin', 'User not allowed');
        const uid = jalur.split('/')[5];
        const isi = json();
        if (req.method === 'POST') {
          if (await satu('select 1 from auth.users where email = lower($1)', [isi.email])) return salahAuth(422, 'email_exists', 'Email exists');
          return kirim(200, pengguna(await satu('insert into auth.users(id, email, sandi) values ($1, lower($2), $3) returning *',
            [randomUUID(), isi.email, hash(isi.password)])));
        }
        if (req.method === 'DELETE') { await db.query('delete from auth.users where id = $1', [uid]); return kirim(200, {}); }
        const baris = await satu(`update auth.users set sandi = coalesce($2, sandi), diblokir = coalesce($3, diblokir) where id = $1 returning *`,
          [uid, isi.password ? hash(isi.password) : null, isi.ban_duration ? isi.ban_duration !== 'none' : null]);
        return baris ? kirim(200, pengguna(baris)) : salahAuth(404, 'user_not_found', 'User not found');
      }
      if (token && token !== 'demo-lokal' && !klaim) return kirim(401, { code: 'PGRST301', message: 'JWT expired', details: null, hint: null });
      if (jalur.startsWith('/rest/v1/rpc/')) {
        const nama = jalur.slice(13).replaceAll('"', '');
        const hasil = await sebagai(klaim, (tx) => tx.query(`select public."${nama}"(data => $1::jsonb) as hasil`, [JSON.stringify(json().data ?? {})]));
        return kirim(200, hasil.rows[0].hasil);
      }
      if (jalur.startsWith('/rest/v1/')) {
        // Cukup untuk pengisian data contoh (upsert) dan pengecekan akses baca.
        const tabel = jalur.slice(9).replaceAll('"', '');
        if (req.method === 'GET') {
          return kirim(200, (await sebagai(klaim, (tx) => tx.query(`select to_jsonb(t) as b from public."${tabel}" t limit 1000`))).rows.map((r) => r.b));
        }
        const baris = json();
        if (!baris.length) return kirim(201, []);
        const kolom = Object.keys(baris[0]).map((k) => `"${k}"`);
        await sebagai(klaim, (tx) => tx.query(`insert into public."${tabel}"(${kolom}) select ${kolom} from
          jsonb_populate_recordset(null::public."${tabel}", $1::jsonb) on conflict (${{ users: 'uid', hari_libur: 'tanggal' }[tabel] ?? 'id'})
          do update set ${kolom.map((k) => `${k} = excluded.${k}`)}`, [JSON.stringify(baris)]));
        return kirim(201, []);
      }
      if (jalur.startsWith('/storage/v1/object/')) {
        const [bucket, ...sisa] = jalur.slice(19).replace(/^authenticated\//, '').split('/');
        const nama = sisa.join('/');
        if (req.method === 'POST') {
          let isi = mentah; let tipe = req.headers['content-type'];
          if (tipe?.startsWith('multipart/')) {
            const form = await new Response(mentah, { headers: { 'Content-Type': tipe } }).formData();
            const berkas = [...form.values()].find((v) => typeof v !== 'string');
            isi = Buffer.from(await berkas.arrayBuffer()); tipe = berkas.type;
          }
          const aturan = await satu('select * from storage.buckets where id = $1', [bucket]);
          if (isi.length > Number(aturan.file_size_limit) || !aturan.allowed_mime_types.includes(tipe)) {
            return kirim(400, { statusCode: '415', error: 'invalid_mime_type', message: 'Berkas tidak diizinkan' });
          }
          await sebagai(klaim, (tx) => tx.query('insert into storage.objects(bucket_id, name, isi, tipe) values ($1, $2, $3, $4)', [bucket, nama, isi, tipe]));
          return kirim(200, { Key: bucket + '/' + nama, Id: randomUUID() });
        }
        if (req.method === 'DELETE') {
          const hasil = await sebagai(klaim, (tx) => tx.query('delete from storage.objects where bucket_id = $1 and name = any($2) returning id, name, bucket_id', [bucket, json().prefixes]));
          return kirim(200, hasil.rows);
        }
        const hasil = await sebagai(klaim, (tx) => tx.query('select isi, tipe from storage.objects where bucket_id = $1 and name = $2', [bucket, nama]));
        if (!hasil.rows.length) return kirim(400, { statusCode: '404', error: 'not_found', message: 'Object not found' });
        return kirim(200, Buffer.from(hasil.rows[0].isi), hasil.rows[0].tipe);
      }
      if (jalur === '/functions/v1/kelola-akun') {
        const jawaban = await fungsi(new Request(asal + jalur, { method: 'POST', body: mentah, headers: { Authorization: req.headers.authorization ?? '' } }));
        return kirim(jawaban.status, await jawaban.json());
      }
      return kirim(404, { message: 'Tidak ada' });
    } catch (salah) {
      if (!salah.code) console.error(salah);
      const status = salah.code === '42501' ? 403 : salah.code === '42883' ? 404 : 400;
      return kirim(status, { code: salah.code ?? '500', message: salah.message, details: salah.detail ?? null, hint: salah.hint ?? null });
    }
  });
  server.keepAliveTimeout = 600000; // Kueri besar tidak memutus koneksi tes.
  await new Promise((siap, gagal) => server.once('error', gagal).listen(port, '127.0.0.1', siap));
  const asal = 'http://127.0.0.1:' + server.address().port;

  // Edge Function asli dijalankan lewat Deno.serve tiruan.
  let fungsi;
  globalThis.Deno = { env: { get: (k) => ({ SUPABASE_URL: asal, SUPABASE_SERVICE_ROLE_KEY: kunciServer,
    SUPABASE_SECRET_KEYS: layanan.kunciLama ? undefined : JSON.stringify({ default: kunciRahasia }) })[k] }, serve: (f) => { fungsi = f; } };
  await import(new URL('supabase/functions/kelola-akun/index.ts?' + asal, akar));
  return Object.assign(layanan, { url: asal, matikan: async () => { server.close(); server.closeAllConnections(); await db.close(); } });
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const folder = process.argv.includes('--simpan') ? fileURLToPath(new URL('.supabase-demo/data', akar)) : undefined;
  const layanan = await nyalakan({ folder });
  const { isiData } = await import('./seed.mjs');
  if (!(await layanan.db.query('select 1 from public.users limit 1')).rows.length) await isiData(layanan.url, kunciServer);
  layanan.siap = true;
  setInterval(() => layanan.db.query('select private.tutup_kedaluwarsa()').catch(console.error), 60000);
  console.log('Server demo siap di ' + layanan.url + '. Biarkan jendela ini terbuka.');
}
