// Edge Function: membuat akun, mereset kata sandi, dan mengubah status akun.
// Hanya fungsi ini yang memakai kunci rahasia server. Kunci itu tersedia otomatis
// di Supabase dan tidak boleh ditaruh di aplikasi Flutter.

const url = Deno.env.get("SUPABASE_URL")!;
// Kunci rahasia baru dipakai bila ada. Kunci service_role lama dihentikan Supabase
// awal 2027. Kunci baru bukan JWT, jadi hanya dikirim lewat header apikey.
function kunciServer(): { apikey: string; Authorization?: string } {
  const baru = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") || "{}").default;
  if (baru) return { apikey: baru };
  const lama = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  return { apikey: lama, Authorization: "Bearer " + lama };
}
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

class Gagal extends Error {
  kode: string;
  constructor(kode: string, pesan: string) {
    super(pesan);
    this.kode = kode;
  }
}
function gagal(kode: string, pesan: string): never {
  throw new Gagal(kode, pesan);
}
const jawab = (isi: unknown, status = 200) =>
  new Response(JSON.stringify(isi), { status, headers: { ...cors, "Content-Type": "application/json" } });

// deno-lint-ignore no-explicit-any
async function api(method: string, path: string, isi?: unknown, token?: string): Promise<{ ok: boolean; isi: any }> {
  const respons = await fetch(url + path, {
    method,
    headers: { ...kunciServer(), ...(token && { Authorization: "Bearer " + token }), "Content-Type": "application/json" },
    body: isi === undefined ? undefined : JSON.stringify(isi),
  });
  const teks = await respons.text();
  return { ok: respons.ok, isi: teks ? JSON.parse(teks) : null };
}
async function rpc(nama: string, data: unknown, token?: string) {
  const hasil = await api("POST", "/rest/v1/rpc/" + nama, { data }, token);
  if (!hasil.ok) {
    if (hasil.isi?.code === "P0001" && hasil.isi.hint) gagal(hasil.isi.hint, hasil.isi.message);
    throw new Error("RPC " + nama + ": " + JSON.stringify(hasil.isi));
  }
  return hasil.isi;
}
function teks(nilai: unknown, label: string): string {
  if (typeof nilai !== "string" || !nilai.trim() || nilai.trim().length > 240) {
    gagal("invalid-argument", label + " tidak valid.");
  }
  return nilai.trim();
}
function sandiAcak() {
  const huruf = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789";
  const acak = crypto.getRandomValues(new Uint32Array(14));
  return Array.from(acak, (n) => huruf[n % huruf.length]).join("");
}

async function buatAkun(pembuat: string | null, data: Record<string, unknown>) {
  const username = teks(data.username, "Username").toLowerCase();
  if (!/^[a-z0-9._-]{3,40}$/.test(username)) gagal("invalid-argument", "Gunakan username 3–40 karakter tanpa spasi.");
  const role = teks(data.role, "Peran");
  if (!["admin", "guru", "siswa", "kepala_sekolah"].includes(role)) gagal("invalid-argument", "Pilih peran yang tersedia.");
  const nama = teks(data.nama, "Nama");
  const password = data.password;
  if (typeof password !== "string" || password.length < 8 || password.length > 72) {
    gagal("invalid-argument", "Gunakan kata sandi 8 sampai 72 karakter.");
  }
  const profil = ["siswa", "guru"].includes(role) ? teks(data.profil, "Profil") : null;
  const akun = await api("POST", "/auth/v1/admin/users", {
    email: username + "@absensi.local",
    password,
    email_confirm: true,
  });
  if (!akun.ok) {
    const kode = akun.isi?.error_code ?? akun.isi?.code;
    if (kode === "email_exists" || kode === "user_already_exists") gagal("already-exists", "Username sudah digunakan.");
    if (kode === "weak_password") gagal("invalid-argument", "Kata sandi terlalu lemah. Gunakan kombinasi yang lebih kuat.");
    throw new Error("Auth: " + JSON.stringify(akun.isi));
  }
  const uid = akun.isi.id as string;
  try {
    await rpc("daftarkanAkun", { uid, username, nama, role, profil, pembuat });
  } catch (kesalahan) {
    await api("DELETE", "/auth/v1/admin/users/" + uid);
    throw kesalahan;
  }
  return { uid, password };
}

// Setiap akun berdiri sendiri: satu yang gagal tidak membatalkan yang lain.
// Tanpa pembuat, admin tidak menerima satu notifikasi per akun.
async function buatAkunMassal(data: Record<string, unknown>) {
  const { role, akun } = data;
  if (role !== "siswa" && role !== "guru") gagal("invalid-argument", "Akun massal hanya untuk siswa dan guru.");
  if (!Array.isArray(akun) || akun.length < 1 || akun.length > 20) gagal("invalid-argument", "Kirim 1 hingga 20 akun.");
  const hasil: unknown[] = [];
  let berikut = 0;
  await Promise.all(Array.from({ length: 4 }, async () => {
    while (berikut < akun.length) {
      const n = berikut++;
      const profil = akun[n]?.profil;
      try {
        await buatAkun(null, { ...akun[n], role });
        hasil[n] = { profil, ok: true };
      } catch (kesalahan) {
        if (!(kesalahan instanceof Gagal)) console.error(kesalahan);
        hasil[n] = { profil, ok: false, pesan: kesalahan instanceof Gagal ? kesalahan.message : "Akun gagal dibuat. Coba lagi." };
      }
    }
  }));
  return { hasil };
}

async function kelolaAkun(pemanggil: string, data: Record<string, unknown>) {
  const uid = teks(data.id, "ID");
  if (!/^[0-9a-f-]{36}$/.test(uid)) gagal("invalid-argument", "ID tidak valid.");
  const path = "/auth/v1/admin/users/" + uid;
  if (data.aksi === "reset") {
    const password = sandiAcak();
    if (!(await api("PUT", path, { password })).ok) gagal("not-found", "Akun sudah tidak tersedia.");
    return { password };
  }
  if (pemanggil === uid) gagal("failed-precondition", "Gunakan akun admin lain untuk mengubah status akun ini.");
  if (data.aksi !== "aktif" && data.aksi !== "nonaktif") gagal("invalid-argument", "Pilih status akun.");
  // Status di database langsung menolak semua permintaan, lalu login ikut diblokir.
  await rpc("ubahStatusAkun", { uid, status: data.aksi });
  const blokir = await api("PUT", path, { ban_duration: data.aksi === "nonaktif" ? "876000h" : "none" });
  if (!blokir.ok) {
    await rpc("ubahStatusAkun", { uid, status: data.aksi === "aktif" ? "nonaktif" : "aktif" });
    throw new Error("Auth: " + JSON.stringify(blokir.isi));
  }
  return { ok: true };
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const token = request.headers.get("Authorization")?.replace(/^Bearer /i, "") ?? "";
    const pengguna = token ? await api("GET", "/auth/v1/user", undefined, token) : { ok: false, isi: null };
    if (!pengguna.ok || !pengguna.isi?.id) gagal("unauthenticated", "Silakan masuk kembali.");
    const profil = await rpc("profilSaya", {}, token);
    if (profil?.status !== "aktif" || profil.role !== "admin") {
      gagal("permission-denied", "Akun tidak memiliki akses untuk tindakan ini.");
    }
    const { nama, data } = await request.json();
    if (nama === "buatAkun") return jawab(await buatAkun(pengguna.isi.id, data ?? {}));
    if (nama === "buatAkunMassal") return jawab(await buatAkunMassal(data ?? {}));
    if (nama === "kelolaAkun") return jawab(await kelolaAkun(pengguna.isi.id, data ?? {}));
    gagal("invalid-argument", "Tindakan tidak dikenal.");
  } catch (kesalahan) {
    if (kesalahan instanceof Gagal) return jawab({ kode: kesalahan.kode, pesan: kesalahan.message }, 400);
    console.error(kesalahan);
    return jawab({ kode: "internal", pesan: "Layanan gagal merespons." }, 500);
  }
});
