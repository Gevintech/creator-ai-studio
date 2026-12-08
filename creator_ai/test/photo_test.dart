import 'dart:typed_data';

import 'package:creator_ai/services/photo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('photo data URIs use the real image type', () {
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
    final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    final webp = Uint8List.fromList('RIFF\x00\x00\x00\x00WEBPVP8 '.codeUnits);
    expect(photoDataUri(jpeg), startsWith('data:image/jpeg;base64,'));
    expect(photoDataUri(png), startsWith('data:image/png;base64,'));
    expect(photoDataUri(webp), startsWith('data:image/webp;base64,'));
  });

  test('unsupported or huge files are rejected', () {
    expect(photoDataUri(Uint8List.fromList([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11])), isNull);
    final big = Uint8List(6 * 1024 * 1024)..setAll(0, [0xFF, 0xD8, 0xFF]);
    expect(photoDataUri(big), isNull);
  });
}
