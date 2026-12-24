import 'package:absensi_nurul_falah/features/promotion_screen.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> room(String id, String level, String major) => {
  'id': id,
  'nama_kelas': id,
  'tingkat': level,
  'jurusan': major,
};

void main() {
  test('Tujuan naik kelas diisi hanya bila tidak meragukan', () {
    expect(
      suggestTargets([
        room('x-ipa', 'X', 'IPA'),
        room('xi-ipa', '11', 'ipa'),
        room('xii-ipa', 'XII', 'IPA'),
        // Dua kelas asal untuk satu tujuan: admin yang memilih.
        room('x-ips-1', 'X', 'IPS'),
        room('x-ips-2', 'X', 'IPS'),
        room('xi-ips', 'XI', 'IPS'),
        room('lain', 'Khusus', 'IPA'),
      ]),
      {'x-ipa': 'xi-ipa', 'xi-ipa': 'xii-ipa', 'xii-ipa': 'lulus'},
    );
  });
}
