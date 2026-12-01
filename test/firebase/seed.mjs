import { demoSubjectFor, demoSubjects } from './demo_subjects.mjs';

// Seeds disposable data only in the local Firebase emulators.
const project = 'demo-absensi-u1';
const port = Number(process.env.DEMO_PORT_OFFSET ?? 0);
const auth = 'http://127.0.0.1:' + (9099+port);
const authAdmin = `${auth}/identitytoolkit.googleapis.com/v1/projects/${project}/accounts`;
const base = `http://127.0.0.1:${8080+port}/v1/projects/${project}/databases/(default)/documents`;

async function request(url, method, data, owner = false) {
  const response = await fetch(url, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(owner ? { Authorization: 'Bearer owner' } : {}),
    },
    body: data === undefined ? undefined : JSON.stringify(data),
  });
  if (!response.ok) throw new Error(`${method} ${new URL(url).pathname}: ${response.status} ${await response.text()}`);
  return response.json();
}

const str = (stringValue) => ({ stringValue });
const time = (value) => ({ timestampValue: new Date(value).toISOString() });
const bool = (booleanValue) => ({ booleanValue });
const timetableOnly = process.argv.includes('--jadwal-demo');
const demo = timetableOnly || process.argv.includes('--demo');
const full = demo || process.argv.includes('--fixture');
const write = (path, fields, merge = false) => {
  const mask = new URLSearchParams();
  if (merge) for (const field of Object.keys(fields)) mask.append('updateMask.fieldPaths', field);
  return request(base + '/' + path + (merge ? '?' + mask : ''), 'PATCH', { fields }, true);
};

const referenceNames = [
  "Alya Putri",
  "Bagas Pratama",
  "Citra Maharani",
  "Dimas Saputra",
  "Elsa Nabila",
  "Fajar Ramadhan",
  "Gita Ananda",
  "Hana Safitri",
  "Iqbal Prasetyo",
  "Jihan Aulia",
  "Kirana Dewi",
  "Lukman Hakim",
  "Maya Lestari",
  "Naufal Rizky",
  "Nisa Rahma",
  "Oki Hartanto",
  "Putri Amelia",
  "Qori Azizah",
  "Raka Aditya",
  "Rania Zahra",
  "Salsa Azzahra",
  "Tegar Maulana",
  "Umi Hanifah",
  "Vina Andini",
  "Wahyu Hidayat",
  "Yasmin Karina",
  "Zaki Nugraha",
  "Zalfa Aisyah",
];
const demoClasses = [
  ['uji', 'XI IPA', 'IPA', 'XI'],
  ['xi-b', 'XI IPS', 'IPS', 'XI'],
  ['x-ipa', 'X IPA', 'IPA', 'X'],
  ['x-ips', 'X IPS', 'IPS', 'X'],
  ['xii-ipa', 'XII IPA', 'IPA', 'XII'],
  ['xii-ips', 'XII IPS', 'IPS', 'XII'],
];
const demoStudents = referenceNames.map((name, index) => {
  const ids = { 0: 'nara', 1: 'uji', 2: 'rana', 5: 'sari' };
  const logins = { 0: 'siswa2', 1: 'siswa', 5: 'siswa3' };
  const classroom = demoClasses[Math.floor(index * demoClasses.length / referenceNames.length)][0];
  return [index + 1, ids[index] ?? 'demo-siswa-' + (index + 1), logins[index], classroom, name];
});
const accounts = [
  ['admin', demo ? 'Pak Arif' : 'Admin', 'admin', true],
  ['guru', demo ? 'Bu Rani' : 'Guru', 'guru', false],
  ['siswa', demo ? referenceNames[1] : 'Siswa', 'siswa', true],
  ['kepsek', demo ? 'Bu Dewi' : 'Kepala Sekolah', 'kepala_sekolah', true],
  ['nonaktif', 'Nonaktif', 'siswa', true],
  ...(full ? [
    ['siswa2', demo ? referenceNames[0] : 'Nara Contoh', 'siswa', true],
    ['siswa3', demo ? referenceNames[5] : 'Sari Contoh', 'siswa', true],
    ['guru2', demo ? 'Pak Hendra' : 'Guru Contoh B', 'guru', true],
  ] : []),
];
const uids = new Map();

if (!timetableOnly) {
  for (const [username, name, role, claims] of accounts) {
    const password = 'ujiSandi123';
    const email = `${username}@absensi.local`;
    const existing = await request(`${authAdmin}:lookup`, 'POST', { email: [email] }, true);
    const account = existing.users?.[0] ?? await request(
      `${auth}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-key`, 'POST', { email, password },
    );
    const uid = account.localId;
    uids.set(username, uid);
    await request(`${authAdmin}:update`, 'POST', {
      localId: uid, password, disableUser: false, customAttributes: JSON.stringify(claims ? { role } : {}),
    }, true);
    await write(`users/${uid}`, {
      username: str(username),
      nama: str(name),
      role: str(username === 'admin' ? 'siswa' : role),
      status: str(username === 'nonaktif' ? 'nonaktif' : 'aktif'),
      ...(username === 'siswa' ? { id_kelas: str('uji') } : {}),
      ...(username === 'siswa2' ? { id_kelas: str('uji') } : {}),
      ...(username === 'siswa3' ? { id_kelas: str('xi-b') } : {}),
      ...(username === 'guru' ? { wali_kelas_id_kelas: str('uji') } : {}),
    });
  }
  await write('kelas/uji', { nama_kelas: str(demo ? 'XI IPA' : 'XI Uji') });
  await write('siswa/uji', { uid: str(uids.get('siswa')), nisn: str('1234567890'), id_kelas: str('uji') });
  await write('guru/uji', { uid: str(uids.get('guru')), nip: str('9876543210'), wali_kelas_id_kelas: str('uji') });
  for (const [id, recipient, title] of [
    ['1', 'admin', 'Notifikasi pertama'],
    ['2', 'admin', 'Notifikasi kedua'],
    ['3', 'guru', 'Notifikasi privat guru'],
  ]) {
    await write(`notifikasi/${id}`, {
      uid_penerima: str(uids.get(recipient)),
      judul: str(title),
      isi: str('Data uji'),
      dibaca: { booleanValue: false },
      waktu: { timestampValue: `2026-11-30T08:0${id}:00Z` },
    });
  }
  process.stdout.write('Akun dan notifikasi uji siap.\n');
}

if (full) {
  const classes = demo ? demoClasses : [['uji','XI Uji','IPA','XI'], ['xi-b','XI B','IPS','XI']];
  const roster = demo ? demoStudents : [
    [1,'uji','siswa','uji','Siswa'], [2,'nara','siswa2','uji','Nara Contoh'],
    [3,'sari','siswa3','xi-b','Sari Contoh'], [4,'rana',null,'uji','Rana Contoh'],
  ];
  if (!timetableOnly) {
    for (const [key, name, major, level] of classes) {
      await write("kelas/" + key, {nama_kelas:str(name), jurusan:str(major), tingkat:str(level)});
    }
    for (const [i, key, user, classroom, name] of roster) {
      await write('siswa/' + key, {
        nisn:str(({ uji: '1234567890', nara: '9000000002', sari: '9000000003', rana: '9000000004' })[key] ?? String(9100000000+i)), nis:str('D'+String(i).padStart(3, '0')),
        nama_siswa:str(name), jenis_kelamin:str(i%2?'L':'P'), alamat:str('Alamat dummy ' + i),
        id_kelas:str(classroom), nama_ortu:str('Wali dummy ' + i), no_hp_ortu:str('0000000000'),
        ...(user ? {uid:str(uids.get(user))} : {}),
      });
    }
    await write('guru/uji',{uid:str(uids.get('guru')),nip:str('9876543210'),nama_guru:str(demo ? 'Bu Rani' : 'Guru'),
      no_hp:str('0000000000'),wali_kelas_id_kelas:str('uji')});
    await write('guru/guru-b',{uid:str(uids.get('guru2')),nip:str('9876543211'),nama_guru:str(demo ? 'Pak Hendra' : 'Guru Contoh B'),
      no_hp:str('0000000000'),wali_kelas_id_kelas:str('')});
    await write('guru/calon',{nip:str('9876543212'),nama_guru:str(demo ? 'Bu Maya' : 'Calon Guru Dummy'),no_hp:str(''),wali_kelas_id_kelas:str('')});
  }
  const subjects = demo ? demoSubjects : {
    matematika: 'Matematika',
    bahasa: 'Bahasa Indonesia',
  };
  for (const [id, name] of Object.entries(subjects)) {
    await write('mata_pelajaran/' + id, {nama_mapel:str(name)});
  }
  const teaching = new Map();
  if (demo) {
    const staff = [
      ['uji', 'Bu Rani', ['matematika', 'fisika']],
      ['guru-b', 'Pak Hendra', ['bahasa', 'bahasa-inggris']],
      ['calon', 'Bu Maya', ['bahasa-arab', 'al-quran-hadis']],
      ['demo-guru-4', 'Pak Yusuf', ['kimia', 'biologi']],
      ['demo-guru-5', 'Bu Ratna', ['ekonomi', 'sosiologi']],
      ['demo-guru-6', 'Pak Nabil', ['geografi', 'pancasila']],
      ['demo-guru-7', 'Bu Farah', ['akidah-akhlak']],
      ['demo-guru-8', 'Pak Ilham', ['fikih']],
    ];
    for (const [index, [teacher, name, subjects]] of staff.entries()) {
      for (const subject of subjects) teaching.set(subject, teacher);
      await write('guru/' + teacher, {
        nip: str(String(9876543210 + index)),
        nama_guru: str(name),
        no_hp: str('0000000000'),
        wali_kelas_id_kelas: str(teacher === 'uji' ? 'uji' : ''),
        id_mapel_1: str(subjects[0]),
        id_mapel_2: str(subjects[1] ?? ''),
        ...(!timetableOnly && teacher === 'uji' ? { uid: str(uids.get('guru')) } :
          !timetableOnly && teacher === 'guru-b' ? { uid: str(uids.get('guru2')) } : {}),
      }, timetableOnly);
    }
  }
  const assignments = classes.map(([room], index) => {
    const primary = index === 0;
    return [
      String.fromCharCode(97 + index), room,
      primary ? 'uji' : 'guru-b', primary ? 'guru' : 'guru2',
      primary ? 'matematika' : 'bahasa',
      roster.filter(([, , , classroom]) => classroom === room),
    ];
  });
  const lessonTimes = [['06:00', '07:00'], ['07:00', '08:00'], ['08:00', '09:00'],
    ['09:00', '10:00'], ['10:00', '11:00'], ['11:00', '12:00']];
  for (let day=1; day<=6; day++) {
    for (const [index, [key, room, teacher, , subject]] of assignments.entries()) {
      const [start, end] = demo ? lessonTimes[index] : ['00:00', '23:59'];
      const lesson = demo ? demoSubjectFor(index, day) : subject;
      await write('jadwal/' + key + day, {
        id_kelas:str(room),id_guru:str(demo ? teaching.get(lesson) : teacher),id_mapel:str(lesson),hari:str(String(day)),
        jam_mulai:str(start),jam_selesai:str(end),
      });
    }
  }
  if (timetableOnly) {
    console.log('Penugasan guru dan jadwal demo diperbarui.');
    process.exit(0);
  }
  const statuses = ['hadir','terlambat','izin','sakit','alpa'];
  for (let offset=0; offset<12; offset++) {
    const day = new Date(Date.now() + 7*3600000 - offset*86400000).toISOString().slice(0,10);
    const midnight=Date.parse(day+'T00:00:00+07:00');
    for (const [key,room,teacher,user,subject,students] of assignments) {
      const session='dummy-'+key+'-'+day;
      const scope={id_kelas:str(room),id_guru:str(teacher),uid_guru:str(uids.get(user)),id_mapel:str(subject),tanggal:time(midnight)};
      await write('sesi_absensi/'+session,{
        ...scope,id_jadwal:str('historis-'+key),status_sesi:str('ditutup'),
        jam_dibuka:time(midnight+7*3600000),batas_tepat_waktu:time(midnight+7*3600000+300000),
        jam_ditutup:time(midnight+7*3600000+600000),
      });
      for (const [index,[number,student,login]] of students.entries()) {
        const referenceStatus = {2:'izin', 13:'sakit', 20:'izin', 28:'alpa'};
        const status = demo && offset === 0
          ? referenceStatus[number] ?? 'hadir'
          : statuses[(offset+index*2+(key==='a'?0:3))%statuses.length];
        await write('absensi/'+session+'_'+student,{
          ...scope,id_sesi:str(session),id_siswa:str(student),uid_siswa:str(login ? uids.get(login) : ''),
          status_absensi:str(status),jam_absen:time(midnight+7*3600000+60000),
          keterangan:str(['izin','sakit'].includes(status)?'Keterangan dummy':''),
          dicatat_oleh:str('sistem'),dikunci:bool(true),
        });
      }
    }
  }
  process.stdout.write('Kelas, jadwal, dan riwayat demo siap.\n');
}
