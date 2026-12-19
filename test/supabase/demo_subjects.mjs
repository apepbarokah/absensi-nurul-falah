export const demoSubjects = {
  matematika: 'Matematika',
  bahasa: 'Bahasa Indonesia',
  'bahasa-inggris': 'Bahasa Inggris',
  'bahasa-arab': 'Bahasa Arab',
  pancasila: 'Pendidikan Pancasila',
  'al-quran-hadis': 'Al-Quran Hadis',
  'akidah-akhlak': 'Akidah Akhlak',
  fikih: 'Fikih',
  fisika: 'Fisika',
  kimia: 'Kimia',
  biologi: 'Biologi',
  ekonomi: 'Ekonomi',
  geografi: 'Geografi',
  sosiologi: 'Sosiologi',
};

const common = [
  'matematika', 'bahasa', 'bahasa-inggris', 'bahasa-arab',
  'pancasila', 'al-quran-hadis', 'akidah-akhlak', 'fikih',
];
const science = ['fisika', 'kimia', 'biologi'];
const social = ['ekonomi', 'geografi', 'sosiologi'];
const scienceClasses = new Set([0, 2, 4]);

export function demoSubjectFor(classIndex, day) {
  const specialist = scienceClasses.has(classIndex) ? science : social;
  return day % 2 === 0
    ? specialist[(classIndex + day / 2 - 1) % specialist.length]
    : common[(classIndex * 3 + (day - 1) / 2) % common.length];
}
