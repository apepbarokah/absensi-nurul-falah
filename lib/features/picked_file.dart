import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Future<Uint8List> readPickedFile(PlatformFile file, int maxBytes) async {
  final length = await file.length();
  if (length != null && length > maxBytes) {
    throw FormatException(
      'Ukuran berkas maksimal ${maxBytes ~/ (1024 * 1024)} MB.',
    );
  }
  final bytes = BytesBuilder(copy: false);
  await for (final part in file.readAsByteStream()) {
    if (bytes.length + part.length > maxBytes) {
      throw FormatException(
        'Ukuran berkas maksimal ${maxBytes ~/ (1024 * 1024)} MB.',
      );
    }
    bytes.add(part);
  }
  return bytes.takeBytes();
}
