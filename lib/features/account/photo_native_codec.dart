import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

Future<Uint8List> encodePhoto(
  Uint8List bytes, {
  required String mime,
  required bool avatar,
  required int maxPixels,
  required int maxBytes,
}) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    getTargetSize: (w, h) {
      if (w * h > maxPixels) {
        throw StateError(
            'Ảnh vượt ${maxPixels ~/ 1000000} megapixel. Hãy thu nhỏ trước khi chọn.');
      }
      final scale = math.min(1.0, (avatar ? 384 : 1800) / math.max(w, h));
      return ui.TargetImageSize(
          width: math.max(1, (w * scale).round()),
          height: math.max(1, (h * scale).round()));
    },
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final w = image.width, h = image.height;
      final side = math.min(w, h).toDouble();
      final bounds = avatar
          ? ui.Rect.fromLTWH((w - side) / 2, (h - side) / 2, side, side)
          : ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
      int? previousWidth, previousHeight;
      for (final limit
          in avatar ? [112] : [1800, 1440, 1120, 880, 704, 560, 416]) {
        final scale = math.min(1.0, limit / math.max(w, h));
        final width = avatar ? 112 : math.max(1, (w * scale).round());
        final height = avatar ? 112 : math.max(1, (h * scale).round());
        if (width == previousWidth && height == previousHeight) continue;
        previousWidth = width;
        previousHeight = height;
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawImageRect(
            image,
            bounds,
            ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
            ui.Paint()..filterQuality = ui.FilterQuality.medium);
        final picture = recorder.endRecording();
        try {
          final result = await picture.toImage(width, height);
          try {
            final data =
                await result.toByteData(format: ui.ImageByteFormat.png);
            if (data != null && data.lengthInBytes <= maxBytes) {
              return data.buffer
                  .asUint8List(data.offsetInBytes, data.lengthInBytes);
            }
          } finally {
            result.dispose();
          }
        } finally {
          picture.dispose();
        }
      }
      throw StateError(
          'Chưa thu nhỏ được ảnh. Hãy cắt phần thừa, giữ đủ nội dung và chọn lại.');
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
