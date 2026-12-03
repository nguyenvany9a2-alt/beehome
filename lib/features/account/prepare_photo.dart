import 'dart:typed_data';
import 'photo_native_codec.dart'
    if (dart.library.js_interop) 'photo_web_codec.dart' as codec;

const evidenceByteLimit = 700 * 1024;

// The Firestore profile allows a data URL of at most 80,000 characters.
const avatarByteLimit = ((80000 - 22) ~/ 4) * 3;

String _photoType(Uint8List bytes) {
  final isPng = bytes.length >= 8 &&
      bytes[0] == 137 &&
      bytes[1] == 80 &&
      bytes[2] == 78 &&
      bytes[3] == 71 &&
      bytes[4] == 13 &&
      bytes[5] == 10 &&
      bytes[6] == 26 &&
      bytes[7] == 10;
  final isJpeg = bytes.length >= 3 &&
      bytes[0] == 255 &&
      bytes[1] == 216 &&
      bytes[2] == 255;
  final isWebP = bytes.length >= 12 &&
      String.fromCharCodes(bytes, 0, 4) == 'RIFF' &&
      String.fromCharCodes(bytes, 8, 12) == 'WEBP';
  if (!isPng && !isJpeg && !isWebP) {
    throw StateError(
        'Chọn ảnh JPG, PNG hoặc WebP. Với PDF hoặc HEIC, hãy xuất trang hoặc ảnh sang JPG/PNG.');
  }
  if (isJpeg) return 'image/jpeg';
  if (isPng) return 'image/png';
  return 'image/webp';
}

Future<Uint8List> preparePickedPhoto(Uint8List bytes,
    {bool avatar = false}) async {
  if (bytes.length > 8 * 1024 * 1024) {
    throw StateError(
        'Tệp vượt 8 MiB. Hãy xuất một bản JPG nhỏ hơn rồi chọn lại.');
  }
  if (bytes.isEmpty) throw StateError('Tệp ảnh trống. Hãy chọn lại ảnh.');
  try {
    return await codec.encodePhoto(bytes,
        mime: _photoType(bytes),
        avatar: avatar,
        maxPixels: avatar ? 40000000 : 50000000,
        maxBytes: avatar ? avatarByteLimit : evidenceByteLimit);
  } on StateError {
    rethrow;
  } catch (_) {
    throw StateError(
        'Không đọc được tệp ảnh. Hãy mở ảnh trên thiết bị, xuất thành JPG hoặc PNG rồi chọn lại.');
  }
}
