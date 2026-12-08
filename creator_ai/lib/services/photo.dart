import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// A photo the user picked, ready to send to the server as a data URI.
class PickedPhoto {
  const PickedPhoto(this.bytes, this.dataUri);
  final Uint8List bytes;
  final String dataUri;
}

/// Image MIME type from the file's first bytes, or null if the server can't take it.
String? sniffImageMime(Uint8List b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'image/jpeg';
  if (b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'image/png';
  if (b.length >= 12 &&
      ascii.decode(b.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
      ascii.decode(b.sublist(8, 12), allowInvalid: true) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

/// Builds the data URI the server accepts, or null for unsupported/too-large files.
String? photoDataUri(Uint8List bytes) {
  final mime = sniffImageMime(bytes);
  if (mime == null || bytes.length > 5 * 1024 * 1024) return null;
  return 'data:$mime;base64,${base64Encode(bytes)}';
}

class PhotoService {
  /// Opens the Android photo picker. Returns null if cancelled.
  /// Throws [PhotoError] if the file can't be used.
  static Future<PickedPhoto?> pick() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1536,
      maxHeight: 1536,
      imageQuality: 88,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    final uri = photoDataUri(bytes);
    if (uri == null) throw const PhotoError('Please choose a JPG, PNG or WebP photo under 5 MB.');
    return PickedPhoto(bytes, uri);
  }
}

class PhotoError implements Exception {
  const PhotoError(this.message);
  final String message;
  @override
  String toString() => message;
}
