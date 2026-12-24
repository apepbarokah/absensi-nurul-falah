import 'dart:math';

import 'package:absensi_nurul_falah/features/account_batch_screen.dart';
import 'package:absensi_nurul_falah/features/report_export.dart';
import 'package:absensi_nurul_falah/features/student_import.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

const fields = ['nisn', 'nama_siswa', 'id_kelas', 'jenis_kelamin', 'nis'];
const classes = {'k1': 'X IPA', 'k2': 'X IPS', 'k3': 'Ganda', 'k4': 'ganda'};

List<Map<String, dynamic>> read(List<List<String>> lines) => studentEntries(
  [fields.take(4).toList(), ...lines],
  fields,
  {'nis'},
  classes,
);

void main() {
  test('Impor menerima nama kelas dan memulihkan nol di depan NISN', () {
    expect(
      read([
        ['81234567', 'Ani', ' x  ipa ', 'p'],
        ['', '', '', ''],
        ['0099999999', 'Budi', 'k2', 'L'],
      ]),
      [
        {
          'nisn': '0081234567',
          'nama_siswa': 'Ani',
          'id_kelas': 'k1',
          'jenis_kelamin': 'P',
          'nis': '',
        },
        {
          'nisn': '0099999999',
          'nama_siswa': 'Budi',
          'id_kelas': 'k2',
          'jenis_kelamin': 'L',
          'nis': '',
        },
      ],
    );
  });

  test('Impor menjelaskan berkas yang salah', () {
    Matcher fails(String text) => throwsA(
      isA<FormatException>().having((e) => e.message, 'pesan', contains(text)),
    );
    const good = ['1234567890', 'Ani', 'k1', 'P'];
    expect(
      () => read([
        good,
        ['1234567891', 'Budi', 'XII', 'L'],
      ]),
      fails('baris 3'),
    );
    expect(
      () => read([
        ['1234567891', 'Budi', 'Ganda', 'L'],
      ]),
      fails('beberapa kelas'),
    );
    expect(() => read([]), fails('1 hingga 500'));
    expect(() => read(List.filled(501, good)), fails('1 hingga 500'));
    expect(
      () => studentEntries(
        [
          ['nama'],
        ],
        fields,
        {'nis'},
        classes,
      ),
      fails('header'),
    );
  });

  test('Daftar akun dipisah per kelas', () {
    final book = Excel.decodeBytes(
      createAccountExcel([
        for (final (name, room) in [
          ('Budi', 'X/1'),
          ('Ani', 'X/1'),
          ('Ci', 'A'),
        ])
          {'nama': name, 'kelas': room, 'username': '001', 'password': 'abc'},
      ]),
    );
    expect(book.tables.keys, ['A 1', 'X 1 2']);
    expect(book.tables['X 1 2']!.rows.map((row) => '${row[1]!.value}'), [
      'Nama',
      'Ani',
      'Budi',
    ]);
    expect('${book.tables['A 1']!.rows[1][2]!.value}', '001');
  });

  test('Kata sandi acak cukup panjang dan mudah dibaca', () {
    final password = randomPassword(Random(1));
    expect(password, matches(RegExp(r'^[a-hjkmnp-z2-9]{8}$')));
    expect(randomPassword(), isNot(randomPassword()));
  });
}
