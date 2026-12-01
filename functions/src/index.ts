import { createHash, randomBytes, timingSafeEqual } from "node:crypto";
import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore, Timestamp, FieldValue } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { getStorage } from "firebase-admin/storage";

initializeApp();
const db = getFirestore();
const auth = getAuth();
const dayMs = 86400000;
const qrRotationMs = 10000;
const qrGraceMs = 2000;
const confirmationMs = 30000;
const wib = (ms = Date.now()) => new Date(ms + 7 * 3600000);
const dateKey = (ms = Date.now()) => wib(ms).toISOString().slice(0, 10);
const at = (day: string, hour = "00:00") => Date.parse(day + "T" + hour + ":00+07:00");
const validDay = (day: string) => /^\d{4}-\d{2}-\d{2}$/.test(day) &&
  Number.isFinite(at(day)) && dateKey(at(day)) === day;
const scheduledOn = (slot, day: string) => slot.tanggal_jadwal
  ? slot.tanggal_jadwal === day
  : Number(slot.hari) === wib(at(day)).getUTCDay();
const roles = ["admin", "guru", "siswa", "kepala_sekolah"];
const statuses = ["hadir", "terlambat", "izin", "sakit", "alpa"];
const fail = (code: ConstructorParameters<typeof HttpsError>[0], message: string) => {
  throw new HttpsError(code, message);
};
function string(value: unknown, label: string, required = true) {
  if (typeof value === "string" && value.trim().length <= 240 && (!required || value.trim())) return value.trim();
  if (!required && (value == null || value === "")) return "";
  return fail("invalid-argument", label + " tidak valid.");
}
function id(value: unknown) {
  const key = string(value, "ID");
  if (!/^[a-zA-Z0-9_-]{1,128}$/.test(key)) fail("invalid-argument", "ID tidak valid.");
  return key;
}
function password(value: unknown) {
  if (typeof value !== "string" || value.length < 8 || value.length > 128) {
    return fail("invalid-argument", "Gunakan kata sandi 8 sampai 128 karakter.");
  }
  return value;
}
const mapDoc = (d) => ({ ...d.data(), id: d.id });
const serialize = (rows) => rows.map(row => Object.fromEntries(Object.entries(row)
  .filter(([key]) => !["token", "kunci"].includes(key))
  .map(([key, value]) => [key, value instanceof Timestamp ? value.toMillis() : value])));
const notify = (uid: string, judul: string, isi: string) => ({
  uid_penerima: uid, judul, isi, dibaca: false, waktu: FieldValue.serverTimestamp(),
});
function endpoint(allowed: string[], handler) {
  return onCall(async (request) => {
    const uid = request.auth?.uid;
    if (!uid) return fail("unauthenticated", "Silakan masuk kembali.");
    const account = (await db.doc("users/" + uid).get()).data();
    const role = request.auth.token.role ?? account?.role;
    if (!account || (account.status ?? "aktif") !== "aktif" || !allowed.includes(role as string)) {
      return fail("permission-denied", "Akun tidak memiliki akses untuk tindakan ini.");
    }
    return handler({ uid, role, account }, request.data ?? {});
  });
}
async function profile(context, kind: string) {
  const result = await db.collection(kind).where("uid", "==", context.uid).limit(1).get();
  if (result.empty) return fail("failed-precondition", "Profil belum terhubung. Hubungi admin.");
  return mapDoc(result.docs[0]);
}

const fields = {
  siswa: ["nisn", "nis", "nama_siswa", "jenis_kelamin", "alamat", "id_kelas", "nama_ortu", "no_hp_ortu"],
  guru: ["nip", "nama_guru", "no_hp", "wali_kelas_id_kelas", "id_mapel_1", "id_mapel_2"],
  kelas: ["nama_kelas", "jurusan", "tingkat"],
  mata_pelajaran: ["nama_mapel"],
  jadwal: ["id_kelas", "id_guru", "id_mapel", "hari", "tanggal_jadwal", "jam_mulai", "jam_selesai"],
};
const optional = ["nis", "alamat", "nama_ortu", "no_hp_ortu", "no_hp", "wali_kelas_id_kelas", "id_mapel_1", "id_mapel_2", "tanggal_jadwal", "hari"];
const masterCollection = (name: unknown): string => {
  if (typeof name === "string" && Object.hasOwn(fields, name)) return name;
  return fail("invalid-argument", "Jenis data tidak dikenal.");
};
async function masterPage(kind: string, entries, next: string | null) {
  if (kind === "siswa") {
    const uids = [...new Set<string>(entries.map(row => row.uid).filter(Boolean))];
    const accounts = uids.length ? await db.getAll(...uids.map(uid => db.doc("users/" + uid))) : [];
    const state = new Map(accounts.map(doc => [doc.id, doc.get("status") ?? "aktif"]));
    entries = entries.map(row => ({ ...row, status_akun: state.get(row.uid) ?? "Belum terhubung" }));
  }
  if (kind === "kelas") {
    entries = await Promise.all(entries.map(async row => {
      const [teacher, pupils] = await Promise.all([
        db.collection("guru").where("wali_kelas_id_kelas", "==", row.id).limit(1).get(),
        db.collection("siswa").where("id_kelas", "==", row.id).count().get(),
      ]);
      return { ...row, wali: teacher.docs[0]?.get("nama_guru") ?? "—", jumlah_siswa: pupils.data().count };
    }));
  }
  return { rows: serialize(entries), next };
}
export const dataMaster = endpoint(["admin"], async (_, data) => {
  const collection = data.jenis === "users" ? "users" : masterCollection(data.jenis);
  let query = db.collection(collection).orderBy("__name__").limit(31);
  if (data.kelas && ["siswa", "jadwal"].includes(collection)) query = query.where("id_kelas", "==", id(data.kelas));
  if (data.cursor) query = query.startAfter(id(data.cursor));
  const search = string(data.cari, "Pencarian", false).toLowerCase();
  const found = [];
  let scanned = 0;
  let cursor: string | undefined = data.cursor ? id(data.cursor) : undefined;
  let next: string | null = null;
  do {
    const page = await (cursor ? query.startAfter(cursor) : query).get();
    for (const entry of page.docs) {
      const row = mapDoc(entry);
      const keys = fields[collection] ?? ["username", "nama", "role", "status"];
      if (!search || keys.some(key => String(row[key] ?? "").toLowerCase().includes(search))) {
        if (found.length === 30) return masterPage(collection, found, next);
        found.push(row);
      }
      cursor = entry.id;
      next = cursor;
      scanned++;
    }
    if (page.size < 31 || !search) break;
    if (scanned >= 310) return masterPage(collection, found, next);
  } while (true);
  return masterPage(collection, found, null);
});
export const imporSiswa = endpoint(["admin"], async (_, data) => {
  if (!Array.isArray(data.rows) || data.rows.length < 1 || data.rows.length > 50) {
    fail("invalid-argument", "Impor mendukung 1 hingga 50 siswa per berkas.");
  }
  const entries = data.rows.map((row, index) => {
    const values = Object.fromEntries(fields.siswa.map(key => [
      key, string(row?.[key], "Baris " + (index + 2) + " " + key, !optional.includes(key)),
    ]));
    if (!/^\d{10}$/.test(values.nisn) || !["L","P"].includes(values.jenis_kelamin)) {
      fail("invalid-argument", "Periksa NISN 10 angka dan jenis kelamin L/P pada baris " + (index + 2) + ".");
    }
    id(values.id_kelas);
    return values;
  });
  if (new Set(entries.map(row => row.nisn)).size !== entries.length) fail("already-exists", "NISN ganda di berkas.");
  await db.runTransaction(async tx => {
    const classes = [...new Set<string>(entries.map(row => row.id_kelas))];
    for (const classroom of await tx.getAll(...classes.map(key => db.doc("kelas/" + key)))) {
      if (!classroom.exists) fail("invalid-argument", "ID kelas tidak ditemukan: " + classroom.id + ".");
    }
    for (const row of entries) {
      if (!(await tx.get(db.collection("siswa").where("nisn", "==", row.nisn).limit(1))).empty) {
        fail("already-exists", "NISN sudah terdaftar: " + row.nisn + ".");
      }
    }
    for (const row of entries) tx.create(db.doc("siswa/nisn_" + row.nisn), row);
  });
  return { jumlah: entries.length };
});
export const simpanMaster = endpoint(["admin"], async (_, data) => {
  const kind = masterCollection(data.jenis);
  const incoming = data.nilai ?? {};
  const values = Object.fromEntries(fields[kind].map(key => [
    key, string(incoming[key], key.replaceAll("_", " "), !optional.includes(key)),
  ]));
  for (const key of ["id_kelas", "id_guru", "id_mapel", "wali_kelas_id_kelas"]) {
    if (values[key]) id(values[key]);
  }
  if (kind === "siswa" && !/^\d{10}$/.test(values.nisn)) fail("invalid-argument", "NISN harus terdiri dari 10 angka.");
  if (kind === "siswa" && !["L", "P"].includes(values.jenis_kelamin)) fail("invalid-argument", "Pilih jenis kelamin L atau P.");
  if (kind === "jadwal") {
    const time = /^(?:[01]\d|2[0-3]):[0-5]\d$/;
    if (values.tanggal_jadwal) {
      if (!validDay(values.tanggal_jadwal)) fail("invalid-argument", "Tanggal jadwal tidak valid.");
      values.hari = String(wib(at(values.tanggal_jadwal)).getUTCDay());
    }
    if (!(values.tanggal_jadwal ? /^[0-6]$/ : /^[1-6]$/).test(values.hari) || !time.test(values.jam_mulai) ||
        !time.test(values.jam_selesai) || values.jam_mulai >= values.jam_selesai) {
      fail("invalid-argument", "Pilih hari dan rentang jam yang valid.");
    }
  }
  const ref = data.id ? db.collection(kind).doc(id(data.id)) : db.collection(kind).doc();
  await db.runTransaction(async (tx) => {
    const current = await tx.get(ref);
    if (data.id && !current.exists) fail("not-found", "Data sudah tidak tersedia.");
    if (kind === "guru") {
      for (const key of ["id_mapel_1", "id_mapel_2"]) {
        if (!Object.hasOwn(incoming, key) && current.exists) values[key] = current.get(key) ?? "";
      }
      if ((!current.exists || values.id_mapel_2 || current.get("id_mapel_1")) && !values.id_mapel_1) {
        fail("invalid-argument", "Pilih mata pelajaran utama guru.");
      }
      if (values.id_mapel_2 && values.id_mapel_1 === values.id_mapel_2) {
        fail("invalid-argument", "Mata pelajaran kedua harus berbeda.");
      }
    }
    const links = { id_kelas: "kelas", id_guru: "guru", id_mapel: "mata_pelajaran",
      id_mapel_1: "mata_pelajaran", id_mapel_2: "mata_pelajaran", wali_kelas_id_kelas: "kelas" };
    for (const [key, target] of Object.entries(links)) {
      if (values[key] && !(await tx.get(db.doc(target + "/" + id(values[key])))).exists) {
        fail("invalid-argument", "Referensi " + target + " sudah tidak tersedia.");
      }
    }
    if (kind === "guru" && values.id_mapel_1) {
      const assigned = [values.id_mapel_1, values.id_mapel_2];
      const slots = await tx.get(db.collection("jadwal").where("id_guru", "==", ref.id));
      const today = dateKey();
      if (slots.docs.some(slot => (!slot.get("tanggal_jadwal") || slot.get("tanggal_jadwal") >= today) &&
          !assigned.includes(slot.get("id_mapel")))) {
        fail("failed-precondition", "Pindahkan jadwal untuk mata pelajaran di luar penugasan guru ini terlebih dahulu.");
      }
    }
    if (kind === "jadwal") {
      const teacher = await tx.get(db.doc("guru/" + values.id_guru));
      const subjects = [teacher.get("id_mapel_1"), teacher.get("id_mapel_2")].filter(Boolean);
      if (subjects.length && !subjects.includes(values.id_mapel)) {
        fail("invalid-argument", "Guru ini tidak mengampu mata pelajaran tersebut.");
      }
      const lock = db.doc("internal/jadwal_" + values.hari);
      await tx.get(lock);
      const day = await tx.get(db.collection("jadwal").where("hari", "==", values.hari));
      const clash = day.docs.map(mapDoc).find(row => row.id !== ref.id &&
        (!row.tanggal_jadwal || !values.tanggal_jadwal || row.tanggal_jadwal === values.tanggal_jadwal) &&
        (row.id_guru === values.id_guru || row.id_kelas === values.id_kelas) &&
        row.jam_mulai < values.jam_selesai && row.jam_selesai > values.jam_mulai);
      if (clash) fail("already-exists", "Jadwal bentrok pada " + clash.jam_mulai + "–" + clash.jam_selesai +
        (clash.id_guru === values.id_guru ? " untuk guru ini." : " untuk kelas ini."));
      tx.set(lock, { changed: FieldValue.serverTimestamp() });
    }
    if (kind === "siswa" || kind === "guru") {
      const key = kind === "siswa" ? "nisn" : "nip";
      const same = await tx.get(db.collection(kind).where(key, "==", values[key]).limit(2));
      if (same.docs.some(doc => doc.id !== ref.id)) fail("already-exists", key.toUpperCase() + " sudah digunakan.");
      const uid = current.data()?.uid;
      if (uid) tx.set(db.doc("users/" + uid), kind === "siswa" ? {id_kelas: values.id_kelas} :
        {wali_kelas_id_kelas: values.wali_kelas_id_kelas}, {merge: true});
    }
    tx.set(ref, values, { merge: true });
  });
  return { id: ref.id };
});
export const hapusMaster = endpoint(["admin"], async (_, data) => {
  const kind = masterCollection(data.jenis);
  const key = id(data.id);
  const checks = {
    kelas: [["siswa", "id_kelas"], ["jadwal", "id_kelas"], ["guru", "wali_kelas_id_kelas"]],
    guru: [["jadwal", "id_guru"]], mata_pelajaran: [["jadwal", "id_mapel"], ["guru", "id_mapel_1"], ["guru", "id_mapel_2"]],
    jadwal: [["sesi_absensi", "id_jadwal"]], siswa: [["absensi", "id_siswa"]],
  };
  await db.runTransaction(async tx => {
    const ref = db.doc(kind + "/" + key);
    const previous = await tx.get(ref);
    if (!previous.exists) fail("not-found", "Data sudah tidak tersedia.");
    if (previous.get("uid")) fail("failed-precondition", "Data masih terhubung ke akun.");
    for (const [collection, field] of checks[kind]) {
      if (!(await tx.get(db.collection(collection).where(field, "==", key).limit(1))).empty) {
        fail("failed-precondition", "Data masih dipakai oleh " + collection.replaceAll("_", " ") + ".");
      }
    }
    tx.delete(ref);
  });
  return { ok: true };
});
export const buatAkun = endpoint(["admin"], async (context, data) => {
  const username = string(data.username, "Username").toLowerCase();
  if (!/^[a-z0-9._-]{3,40}$/.test(username)) fail("invalid-argument", "Gunakan username 3–40 karakter tanpa spasi.");
  const role = string(data.role, "Peran");
  if (!roles.includes(role)) fail("invalid-argument", "Pilih peran yang tersedia.");
  const name = string(data.nama, "Nama");
  const temporary = password(data.password);
  const link = ["siswa", "guru"].includes(role) ? db.doc(role + "/" + id(data.profil)) : null;
  let created;
  try {
    created = await auth.createUser({ email: username + "@absensi.local", password: temporary, displayName: name });
  } catch (error) {
    if (error.code === "auth/email-already-exists") fail("already-exists", "Username sudah digunakan.");
    throw error;
  }
  try {
    await auth.setCustomUserClaims(created.uid, { role });
    await db.runTransaction(async tx => {
      const previous = link ? await tx.get(link) : null;
      if (link && (!previous.exists || previous.get("uid"))) fail("failed-precondition", "Profil tidak tersedia atau sudah terhubung.");
      if (link) tx.update(link, { uid: created.uid });
      tx.create(db.doc("users/" + created.uid), {
        username, nama: name, role, status: "aktif", dibuat_pada: FieldValue.serverTimestamp(),
        id_kelas: previous?.get("id_kelas") ?? "", wali_kelas_id_kelas: previous?.get("wali_kelas_id_kelas") ?? "",
      });
      tx.create(db.collection("notifikasi").doc(), notify(context.uid, "Akun baru dibuat", name));
    });
  } catch (error) {
    await auth.deleteUser(created.uid);
    throw error;
  }
  return { uid: created.uid, password: temporary };
});
export const kelolaAkun = endpoint(["admin"], async (context, data) => {
  const uid = id(data.id);
  const ref = db.doc("users/" + uid);
  if (!(await ref.get()).exists) fail("not-found", "Akun sudah tidak tersedia.");
  if (data.aksi === "reset") {
    const temporary = randomBytes(12).toString("base64url");
    await auth.updateUser(uid, { password: temporary });
    return { password: temporary };
  }
  if (context.uid === uid) fail("failed-precondition", "Gunakan akun admin lain untuk mengubah status akun ini.");
  if (!["aktif", "nonaktif"].includes(data.aksi)) fail("invalid-argument", "Pilih status akun.");
  const previous = await auth.getUser(uid);
  await auth.updateUser(uid, { disabled: data.aksi === "nonaktif" });
  try {
    await ref.update({ status: data.aksi });
  } catch (error) {
    await auth.updateUser(uid, { disabled: previous.disabled });
    throw error;
  }
  return { ok: true };
});

async function schedules(context) {
  const query = db.collection("jadwal");
  if (context.role === "guru") return (await query.where("id_guru", "==", (await profile(context, "guru")).id).limit(200).get()).docs.map(mapDoc);
  if (context.role === "siswa") return (await query.where("id_kelas", "==", (await profile(context, "siswa")).id_kelas).limit(200).get()).docs.map(mapDoc);
  return [];
}
async function labels(rows) {
  const keys = { id_kelas: ["kelas", "nama_kelas"], id_mapel: ["mata_pelajaran", "nama_mapel"],
    id_guru: ["guru", "nama_guru"], id_siswa: ["siswa", "nama_siswa"] };
  const catalog = new Map();
  for (const [field, [kind, name]] of Object.entries(keys)) {
    const ids = [...new Set<string>(rows.map(row => row[field]).filter(Boolean))];
    if (!ids.length) continue;
    for (let start = 0; start < ids.length; start += 100) {
      const docs = await db.getAll(...ids.slice(start, start + 100).map(key => db.doc(kind + "/" + key)));
      for (const doc of docs) {
        catalog.set(field + "/" + doc.id, doc.get(name) ?? doc.id);
        if (field === "id_siswa") catalog.set("nisn/" + doc.id, doc.get("nisn") ?? "");
      }
    }
  }
  return rows.map(row => ({
    ...row, kelas: catalog.get("id_kelas/" + row.id_kelas) ?? row.id_kelas ?? "",
    mapel: catalog.get("id_mapel/" + row.id_mapel) ?? row.id_mapel ?? "",
    guru: catalog.get("id_guru/" + row.id_guru) ?? row.id_guru ?? "",
    siswa: catalog.get("id_siswa/" + row.id_siswa) ?? row.id_siswa ?? "",
    nisn: catalog.get("nisn/" + row.id_siswa) ?? "",
  }));
}
export const jadwalSaya = endpoint(["guru", "siswa"], async context => ({
  hari: wib().getUTCDay(), tanggal: dateKey(),
  rows: serialize(await labels(await schedules(context))),
}));
export const buatSesi = endpoint(["guru"], async (context, data) => {
  const guru = await profile(context, "guru");
  const schedule = db.doc("jadwal/" + id(data.id_jadwal));
  const duration = data.durasi;
  const late = data.batas;
  const manual = data.mode === "manual";
  if (!manual && (![5, 10, 15, 30].includes(duration) || ![5, 10, 15].includes(late))) fail("invalid-argument", "Pilih durasi dan batas tepat waktu.");
  const token = manual ? null : randomBytes(24).toString("base64url");
  const today = dateKey();
  if (data.tanggal != null && data.tanggal !== today) {
    fail("failed-precondition", "Absensi hanya bisa dibuka pada tanggal pelajaran.");
  }
  const ref = db.doc("sesi_absensi/" + schedule.id + "_" + today);
  await db.runTransaction(async tx => {
    const [slot, existing] = await Promise.all([tx.get(schedule), tx.get(ref)]);
    const jadwal = slot.data();
    if (!jadwal || jadwal.id_guru !== guru.id) fail("permission-denied", "Jadwal ini bukan milik Anda.");
    const now = Date.now();
    const end = at(today, jadwal.jam_selesai);
    if (dateKey(now) !== today || !scheduledOn(jadwal, today) || now < at(today, jadwal.jam_mulai) || now >= end) {
      fail("failed-precondition", "Sesi hanya bisa dibuka saat jam pelajaran.");
    }
    if (existing.exists) fail("already-exists", "Sesi jadwal ini sudah dibuat.");
    tx.create(ref, {
      id_jadwal: schedule.id, id_guru: guru.id, uid_guru: context.uid, id_kelas: jadwal.id_kelas, id_mapel: jadwal.id_mapel,
      tanggal: Timestamp.fromMillis(at(today)), jam_dibuka: Timestamp.fromMillis(now),
      jam_ditutup: Timestamp.fromMillis(manual ? end : Math.min(end, now + duration * 60000)),
      batas_tepat_waktu: Timestamp.fromMillis(manual ? end : now + late * 60000), status_sesi: "aktif",
      mode_absensi: manual ? "manual" : "qr",
    });
    if (token) tx.create(ref.collection("rahasia").doc("token"), { token, rotated: now });
  });
  return { id_sesi: ref.id, token };
});
export const sesiSaya = endpoint(["guru", "siswa"], async context => {
  const kind = context.role;
  const owner = await profile(context, kind);
  const field = kind === "guru" ? "id_guru" : "id_kelas";
  const query = db.collection("sesi_absensi").where(field, "==", kind === "guru" ? owner.id : owner.id_kelas)
    .where("tanggal", "==", Timestamp.fromMillis(at(dateKey()))).limit(200);
  let sessions = await query.get();
  const expired = sessions.docs.filter(doc => doc.get("status_sesi") === "aktif" && doc.get("jam_ditutup").toMillis() <= Date.now());
  if (expired.length) {
    await Promise.all(expired.map(doc => closeSession(doc.id)));
    sessions = await query.get();
  }
  return { rows: serialize(await labels(sessions.docs.map(mapDoc)
    .filter(row => kind === "guru" || row.mode_absensi !== "manual"))) };
});
export const tokenSesi = endpoint(["guru"], async (context, data) => {
  const ref = db.doc("sesi_absensi/" + id(data.id_sesi));
  const tokenRef = ref.collection("rahasia").doc("token");
  return db.runTransaction(async tx => {
    const [session, secret] = await Promise.all([tx.get(ref), tx.get(tokenRef)]);
    const now = Date.now();
    if (session.get("uid_guru") !== context.uid) fail("permission-denied", "Sesi tidak dapat dibuka.");
    if (session.get("status_sesi") !== "aktif" || session.get("jam_ditutup").toMillis() <= now) {
      fail("deadline-exceeded", "QR sudah berakhir.");
    }
    if (session.get("mode_absensi") === "manual") fail("failed-precondition", "Sesi ini memakai absensi manual.");
    const rotated = secret.get("rotated") ?? 0;
    const nextRotation = rotated + qrRotationMs;
    if (now < nextRotation) return { token: secret.get("token"), refreshAfterMs: nextRotation - now };
    const token = randomBytes(24).toString("base64url");
    tx.set(tokenRef, {
      token, rotated: now, previous: secret.get("token") ?? "",
      previousUntil: Math.min(now + qrGraceMs, nextRotation + qrGraceMs),
    });
    return { token, refreshAfterMs: qrRotationMs };
  });
});
export const tambahWaktuSesi = endpoint(["guru"], async (context, data) => {
  const ref = db.doc("sesi_absensi/" + id(data.id_sesi));
  return db.runTransaction(async tx => {
    const doc = await tx.get(ref);
    if (doc.get("uid_guru") !== context.uid) fail("permission-denied", "Sesi ini bukan milik Anda.");
    const session = doc.data();
    const current = session.jam_ditutup.toMillis();
    if (session.status_sesi !== "aktif" || current <= Date.now()) fail("deadline-exceeded", "QR sudah berakhir.");
    const schedule = await tx.get(db.doc("jadwal/" + session.id_jadwal));
    if (!schedule.exists) fail("failed-precondition", "Jadwal sesi sudah tidak tersedia.");
    const end = Math.min(current + 5 * 60000,
      session.jam_dibuka.toMillis() + 60 * 60000,
      at(dateKey(session.tanggal.toMillis()), schedule.get("jam_selesai")));
    if (end <= current) fail("failed-precondition", "Batas jam pelajaran atau durasi sesi sudah tercapai.");
    tx.update(ref, {jam_ditutup: Timestamp.fromMillis(end)});
    return { jam_ditutup: end };
  });
});
function statusAt(session, now = Date.now()) {
  return now <= session.batas_tepat_waktu.toMillis() ? "hadir" : "terlambat";
}
async function verify(tx, context, data, studentId: string, confirm = false) {
  const ref = db.doc("sesi_absensi/" + id(data.id_sesi));
  const receipt = ref.collection("rahasia").doc("scan_" + studentId);
  const useReceipt = confirm && data.bukti_pindai != null;
  const supplied = string(useReceipt ? data.bukti_pindai : data.token, "Kode QR");
  const studentRef = db.doc("siswa/" + studentId);
  const attendance = db.doc("absensi/" + ref.id + "_" + studentId);
  const [doc, secret, existing, studentDoc] = await Promise.all([
    tx.get(ref), tx.get(useReceipt ? receipt : ref.collection("rahasia").doc("token")),
    tx.get(attendance), tx.get(studentRef),
  ]);
  const session = doc.data();
  const now = Date.now();
  const rotated = secret.get("rotated");
  const tokens = useReceipt
    ? (secret.get("uid") === context.uid && now < (secret.get("expires") ?? 0) ? [secret.get("token")] : [])
    : (rotated == null || now < rotated + qrRotationMs + qrGraceMs ? [secret.get("token")] : []);
  if (!useReceipt && now < (secret.get("previousUntil") ?? 0)) tokens.push(secret.get("previous"));
  const matches = tokens.some(token => typeof token === "string" &&
    Buffer.byteLength(supplied) === Buffer.byteLength(token) &&
    timingSafeEqual(Buffer.from(supplied), Buffer.from(token)));
  if (!session || !matches) {
    fail("invalid-argument", "QR tidak valid. Pindai QR dari guru.");
  }
  const student = studentDoc.data();
  if (!student || student.uid !== context.uid || student.id_kelas !== session.id_kelas) fail("permission-denied", "QR ini untuk kelas lain.");
  if (session.status_sesi !== "aktif" || Date.now() >= session.jam_ditutup.toMillis()) fail("deadline-exceeded", "QR sudah berakhir. Minta guru membuka sesi baru.");
  if (Date.now() < session.jam_dibuka.toMillis()) fail("failed-precondition", "Absensi hanya bisa dilakukan saat jam pelajaran.");
  if (existing.exists) {
    const status = existing.get("status_absensi");
    const stamp = existing.get("jam_absen")?.toMillis();
    throw new HttpsError("already-exists", "Anda sudah absen di sesi ini.", { status, stamp });
  }
  return { ref, attendance, session, student, receipt };
}
function record(session, sessionId, studentId, student, status, via, note = "", locked = false) {
  return {
    id_sesi: sessionId, id_siswa: studentId, uid_siswa: student.uid ?? "",
    id_kelas: session.id_kelas, id_guru: session.id_guru, uid_guru: session.uid_guru,
    id_mapel: session.id_mapel, tanggal: session.tanggal, jam_absen: FieldValue.serverTimestamp(),
    status_absensi: status, dicatat_oleh: via, keterangan: note, dikunci: locked,
  };
}
export const validasiQr = endpoint(["siswa"], async (context, data) => {
  const student = await profile(context, "siswa");
  const proof = randomBytes(24).toString("base64url");
  const session = await db.runTransaction(async tx => {
    const validated = await verify(tx, context, data, student.id);
    tx.set(validated.receipt, {
      token: proof, uid: context.uid,
      expires: Math.min(Date.now() + confirmationMs, validated.session.jam_ditutup.toMillis()),
    });
    return validated.session;
  });
  return { ...serialize(await labels([session]))[0], status: statusAt(session), bukti_pindai: proof };
});
export const konfirmasiAbsensi = endpoint(["siswa"], async (context, data) => {
  const student = await profile(context, "siswa");
  return db.runTransaction(async tx => {
    const { session, attendance, ref, student: liveStudent } = await verify(tx, context, data, student.id, true);
    const now = Date.now();
    const status = statusAt(session, now);
    tx.create(attendance, record(session, ref.id, student.id, liveStudent, status, "siswa"));
    tx.create(db.collection("notifikasi").doc(), notify(context.uid, "Absensi berhasil dicatat", status === "hadir" ? "Hadir" : "Terlambat"));
    return { status, waktu: now };
  });
});
export const daftarHadir = endpoint(["guru", "admin", "kepala_sekolah"], async (context, data) => {
  const key = id(data.id_sesi);
  const ref = db.doc("sesi_absensi/" + key);
  let session = (await ref.get()).data();
  if (!session) fail("not-found", "Sesi tidak ditemukan.");
  if (context.role === "guru" && session.uid_guru !== context.uid &&
      (await profile(context, "guru")).wali_kelas_id_kelas !== session.id_kelas) fail("permission-denied", "Sesi berada di luar cakupan Anda.");
  if (session.status_sesi === "aktif" && session.jam_ditutup.toMillis() <= Date.now()) {
    await closeSession(key);
    session = (await ref.get()).data();
  }
  const roster = await db.collection("siswa").where("id_kelas", "==", session.id_kelas).limit(400).get();
  const attendance = await db.collection("absensi").where("id_sesi", "==", key).limit(400).get();
  const byStudent = new Map(attendance.docs.map(doc => [doc.get("id_siswa"), mapDoc(doc)]));
  return { session: serialize(await labels([session]))[0], rows: serialize(roster.docs.map(doc => ({
    id: doc.id, siswa: doc.get("nama_siswa"), nisn: doc.get("nisn"), ...byStudent.get(doc.id), id_siswa: doc.id,
  }))) };
});
async function saveManualAttendance(context, data, allowed: string[]) {
  const key = id(data.id_sesi);
  const studentId = id(data.id_siswa);
  if (!allowed.includes(data.status)) fail("invalid-argument", "Status absensi tidak valid.");
  const excused = data.status === "izin" || data.status === "sakit";
  const note = string(data.keterangan, "Keterangan", excused);
  if (data.lampiran && !excused) fail("invalid-argument", "Lampiran hanya untuk Izin atau Sakit.");
  let uploaded: { path: string; name: string; type: string } | undefined;
  const target = db.doc("absensi/" + key + "_" + studentId);
  const sessionRef = db.doc("sesi_absensi/" + key);
  if (data.lampiran) {
    const session = await sessionRef.get();
    if (!session.exists || (context.role === "guru" && session.get("uid_guru") !== context.uid)) {
      fail("permission-denied", "Sesi ini berada di luar cakupan Anda.");
    }
    if (typeof data.lampiran.bytes !== "string" || data.lampiran.bytes.length > 2800000 ||
        !/^[A-Za-z0-9+/]+={0,2}$/.test(data.lampiran.bytes)) fail("invalid-argument", "Lampiran maksimal 2 MB.");
    const bytes = Buffer.from(data.lampiran.bytes, "base64");
    const type = bytes.subarray(0, 5).toString() === "%PDF-" ? "application/pdf" :
      bytes.subarray(0, 8).toString("hex") === "89504e470d0a1a0a" ? "image/png" :
      bytes.subarray(0, 3).toString("hex") === "ffd8ff" ? "image/jpeg" : null;
    if (!type || bytes.length > 2 * 1024 * 1024) fail("invalid-argument", "Gunakan PDF, PNG, atau JPG maksimal 2 MB.");
    const baseName = string(data.lampiran.name, "Nama lampiran").replace(/[^\p{L}\p{N} ._-]/gu, "_");
    const extension = {"application/pdf":"pdf","image/png":"png","image/jpeg":"jpg"}[type];
    uploaded = {path:"lampiran_absensi/" + key + "/" + studentId + "/" + randomBytes(16).toString("hex"), name:baseName.replace(/\.[^.]+$/, "") + "." + extension, type};
    await attachmentBucket().file(uploaded.path).save(bytes, {resumable:false, metadata:{contentType:type, cacheControl:"private, no-store"}});
  }
  try {
  const previousPath = await db.runTransaction(async tx => {
    const [ref, student, previous] = await Promise.all([
      tx.get(sessionRef), tx.get(db.doc("siswa/" + studentId)), tx.get(target),
    ]);
    const session = ref.data();
    if (!session || !student.exists || student.get("id_kelas") !== session.id_kelas) fail("not-found", "Sesi atau siswa tidak ditemukan.");
    if (context.role === "guru" && session.uid_guru !== context.uid) fail("permission-denied", "Sesi ini bukan milik Anda.");
    if (session.status_sesi !== "aktif" || session.jam_ditutup.toMillis() <= Date.now() || previous.get("dikunci") === true) {
      fail("failed-precondition", "Data sesi sudah dikunci atau durasi sesi telah berakhir.");
    }
    const attachment = excused ? uploaded ?? previous.get("lampiran") : undefined;
    tx.set(target, { ...record(session, key, studentId, student.data(), data.status, context.role, note),
      ...(attachment ? {lampiran:attachment} : {}) });
    return uploaded || !excused ? previous.get("lampiran.path") : undefined;
  });
  if (previousPath) await deleteAttachment(previousPath);
  } catch (error) {
    if (uploaded) await deleteAttachment(uploaded.path);
    throw error;
  }
  return { ok: true };
}
export const inputIzinSakit = endpoint(["guru", "admin"], (context, data) =>
  saveManualAttendance(context, data, ["izin", "sakit"]));
export const simpanAbsensiManual = endpoint(["guru"], (context, data) =>
  saveManualAttendance(context, data, statuses));
function attachmentBucket() {
  return process.env.FIREBASE_STORAGE_EMULATOR_HOST
    ? getStorage().bucket("demo-absensi-u1.appspot.com")
    : getStorage().bucket();
}
async function deleteAttachment(path: string) {
  try { await attachmentBucket().file(path).delete({ignoreNotFound:true}); }
  catch (error) { console.error("Pembersihan lampiran tertunda", error); }
}
export const bukaLampiran = endpoint(roles, async (context, data) => {
  const doc = await db.doc("absensi/" + id(data.id)).get();
  if (!doc.exists) fail("not-found", "Catatan tidak ditemukan.");
  if (context.role === "siswa" && doc.get("uid_siswa") !== context.uid ||
      context.role === "guru" && doc.get("uid_guru") !== context.uid &&
      (await profile(context, "guru")).wali_kelas_id_kelas !== doc.get("id_kelas")) {
    fail("permission-denied", "Lampiran berada di luar cakupan Anda.");
  }
  const file = doc.get("lampiran");
  if (!file?.path) fail("not-found", "Catatan ini tidak memiliki lampiran.");
  const [bytes] = await attachmentBucket().file(file.path).download();
  return { name: file.name, type: file.type, bytes: bytes.toString("base64") };
});

export const simpanPerangkatPush = endpoint(roles, async (context, data) => {
  const token = string(data.token, "Token perangkat");
  const key = createHash("sha256").update(token).digest("hex");
  const ref = db.doc("perangkat_push/" + key);
  if (data.hapus === true) {
    await db.runTransaction(async tx => {
      const doc = await tx.get(ref);
      if (doc.get("uid") === context.uid) tx.delete(ref);
    });
  } else {
    await ref.set({ uid:context.uid, token, diperbarui:FieldValue.serverTimestamp() });
  }
  return {ok:true};
});
export const kirimPush = onDocumentCreated("notifikasi/{id}", async event => {
  if (process.env.FUNCTIONS_EMULATOR === "true") return;
  const uid = event.data?.get("uid_penerima");
  if (typeof uid !== "string") return;
  const user = await db.doc("users/" + uid).get();
  if (!user.exists || (user.get("status") ?? "aktif") !== "aktif") return;
  const devices = await db.collection("perangkat_push").where("uid","==",uid).limit(20).get();
  if (devices.empty) return;
  const result = await getMessaging().sendEachForMulticast({
    tokens:devices.docs.map(doc => doc.get("token")),
    notification:{title:"Absensi MA Nurul Falah",body:"Ada notifikasi baru. Buka aplikasi untuk membaca."},
  });
  await Promise.all(result.responses.map((entry, index) => {
    if (entry.error?.code !== "messaging/registration-token-not-registered") return;
    const device = devices.docs[index];
    return db.runTransaction(async tx => {
      if ((await tx.get(device.ref)).get("uid") === uid) tx.delete(device.ref);
    });
  }));
});
async function closeSession(key: string, uid?: string) {
  const ref = db.doc("sesi_absensi/" + key);
  return db.runTransaction(async tx => {
    const snapshot = await tx.get(ref);
    const session = snapshot.data();
    if (!session || (uid && session.uid_guru !== uid)) fail("permission-denied", "Sesi tidak dapat ditutup.");
    if (session.status_sesi === "ditutup") return { alpa: 0 };
    if (!uid && session.jam_ditutup.toMillis() > Date.now()) return { alpa: 0 };
    const [roster, previous] = await Promise.all([
      tx.get(db.collection("siswa").where("id_kelas", "==", session.id_kelas).limit(250)),
      tx.get(db.collection("absensi").where("id_sesi", "==", key).limit(250)),
    ]);
    const registered = new Set(previous.docs.map(doc => doc.get("id_siswa")));
    const missing = roster.docs.filter(doc => !registered.has(doc.id));
    if (roster.size >= 250 || previous.size >= 250 || previous.size + missing.length * 2 >= 498) {
      fail("resource-exhausted", "Kelas terlalu besar untuk ditutup sekaligus. Hubungi admin.");
    }
    for (const doc of previous.docs) tx.update(doc.ref, { dikunci: true });
    for (const student of missing) {
      tx.create(db.doc("absensi/" + key + "_" + student.id), record(session, key, student.id, student.data(), "alpa", "sistem", "", true));
      if (student.get("uid")) tx.create(db.collection("notifikasi").doc(), notify(student.get("uid"), "Anda dicatat Alpa", "Guru menutup sesi absensi."));
    }
    tx.update(ref, { status_sesi: "ditutup", ditutup_pada: FieldValue.serverTimestamp() });
    if (!uid) tx.create(db.collection("notifikasi").doc(), notify(session.uid_guru, "Sesi ditutup otomatis", "Waktu sesi absensi telah berakhir."));
    return { alpa: missing.length };
  });
}
export const tutupSesi = endpoint(["guru"], async (context, data) => closeSession(id(data.id_sesi), context.uid));
export const tutupSesiOtomatis = onSchedule("every 2 minutes", async () => {
  const active = await db.collection("sesi_absensi").where("status_sesi", "==", "aktif")
    .where("jam_ditutup", "<=", Timestamp.now()).limit(50).get();
  const results = await Promise.allSettled(active.docs.map(doc => closeSession(doc.id)));
  for (const result of results) if (result.status === "rejected") console.error(result.reason);
});
function parsePeriod(data) {
  const from = string(data.dari ?? dateKey(Date.now() - 30 * dayMs), "Tanggal awal");
  const to = string(data.sampai ?? dateKey(), "Tanggal akhir");
  const start = at(from);
  const end = at(to);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(from) || !/^\d{4}-\d{2}-\d{2}$/.test(to) ||
      !Number.isFinite(start) || !Number.isFinite(end) || dateKey(start) !== from || dateKey(end) !== to ||
      end < start || end - start > 366 * dayMs) fail("invalid-argument", "Pilih rentang tanggal yang valid hingga satu tahun.");
  return [Timestamp.fromMillis(start), Timestamp.fromMillis(end + dayMs)];
}
async function attendanceRows(context, data) {
  const [from, to] = parsePeriod(data);
  let query: FirebaseFirestore.Query = db.collection("absensi").where("tanggal", ">=", from).where("tanggal", "<", to);
  if (data.kelas) query = query.where("id_kelas", "==", id(data.kelas));
  if (data.mapel) query = query.where("id_mapel", "==", id(data.mapel));
  if (Array.isArray(data.status) && data.status.length && data.status.every(status => statuses.includes(status))) {
    query = query.where("status_absensi", "in", [...new Set(data.status)]);
  }
  if (context.role === "siswa") query = query.where("id_siswa", "==", (await profile(context, "siswa")).id);
  if (context.role === "admin" && data.siswa) query = query.where("id_siswa", "==", id(data.siswa));
  let queries = [query];
  if (context.role === "guru") {
    const guru = await profile(context, "guru");
    queries = [query.where("id_guru", "==", guru.id)];
    if (guru.wali_kelas_id_kelas && (!data.kelas || data.kelas === guru.wali_kelas_id_kelas)) {
      queries.push(data.kelas ? query : query.where("id_kelas", "==", guru.wali_kelas_id_kelas));
    }
  }
  const result = await Promise.all(queries.map(item => item.limit(1501).get()));
  const rows = [...new Map(result.flatMap(page => page.docs.map(doc => [doc.id, mapDoc(doc)]))).values()];
  if (rows.length > 1500) fail("resource-exhausted", "Data terlalu besar. Persempit periode atau filter.");
  return rows;
}
export const rekapAbsensi = endpoint(roles, async (context, data) => ({
  rows: serialize(await labels(await attendanceRows(context, data))),
}));
export const filterRekap = endpoint(roles, async context => {
  const catalog = async (collection, label) => (await db.collection(collection).orderBy(label).limit(200).get())
    .docs.map(doc => ({ id: doc.id, nama: doc.get(label) }));
  if (["admin", "kepala_sekolah"].includes(context.role)) {
    const [kelas, mapel] = await Promise.all([catalog("kelas", "nama_kelas"), catalog("mata_pelajaran", "nama_mapel")]);
    return { kelas, mapel };
  }
  let items = await schedules(context);
  if (context.role === "guru") {
    const teacher = await profile(context, "guru");
    if (teacher.wali_kelas_id_kelas) {
      const classroom = await db.collection("jadwal").where("id_kelas", "==", teacher.wali_kelas_id_kelas).limit(200).get();
      items = [...items, ...classroom.docs.map(mapDoc)];
    }
  }
  const expanded = await labels(items);
  const distinct = (field, label) => [...new Map(expanded.map(row => [row[field], { id: row[field], nama: row[label] }])).values()];
  return { kelas: distinct("id_kelas", "kelas"), mapel: distinct("id_mapel", "mapel") };
});
export const berandaData = endpoint(roles, async context => {
  if (context.role === "guru" || context.role === "siswa") {
    return { rows: serialize(await labels(await schedules(context))) };
  }
  const today = dateKey();
  const time = Timestamp.fromMillis(at(today));
  const month = Timestamp.fromMillis(at(today.slice(0, 7) + "-01"));
  const daily = db.collection("absensi").where("tanggal", "==", time);
  const monthly = db.collection("absensi").where("tanggal", ">=", month);
  const count = async query => (await query.count().get()).data().count;
  const totals = await Promise.all([
    count(db.collection("siswa")), count(db.collection("guru")), count(db.collection("kelas")),
    count(db.collection("sesi_absensi").where("status_sesi", "==", "aktif").where("jam_ditutup", ">", Timestamp.now())),
    count(daily), count(daily.where("status_absensi", "in", ["hadir", "terlambat"])),
    count(daily.where("status_absensi", "==", "alpa")), count(monthly),
    count(monthly.where("status_absensi", "in", ["hadir", "terlambat"])),
  ]);
  const active = await db.collection("sesi_absensi").where("status_sesi", "==", "aktif")
    .where("jam_ditutup", ">", Timestamp.now()).limit(30).get();
  return { totals, sessions: serialize(await labels(active.docs.map(mapDoc))) };
});
