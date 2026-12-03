import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:web/web.dart' as web;

Future<web.Blob> _toBlob(web.HTMLCanvasElement canvas, String mime,
    [double? quality]) {
  final result = Completer<web.Blob>();
  final callback = ((web.Blob? blob) {
    if (blob == null) {
      result.completeError(StateError(
          'Trình duyệt chưa xuất được ảnh. Hãy thử chọn lại một ảnh nhỏ hơn.'));
    } else {
      result.complete(blob);
    }
  }).toJS;
  canvas.toBlob(callback, mime, quality?.toJS);
  return result.future;
}

Future<Uint8List> encodePhoto(
  Uint8List bytes, {
  required String mime,
  required bool avatar,
  required int maxPixels,
  required int maxBytes,
}) async {
  final input = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(input);
  final image = web.HTMLImageElement();
  final canvas = web.HTMLCanvasElement();
  try {
    final loaded = Completer<void>();
    image.onload = ((web.Event _) {
      if (!loaded.isCompleted) loaded.complete();
    }).toJS;
    image.onerror = ((web.Event _) {
      if (!loaded.isCompleted) {
        loaded.completeError(StateError(
            'Không đọc được tệp ảnh. Hãy mở ảnh trên thiết bị, xuất thành JPG hoặc PNG rồi chọn lại.'));
      }
    }).toJS;
    image.src = url;
    await loaded.future.timeout(const Duration(seconds: 20), onTimeout: () {
      throw StateError(
          'Trình duyệt đọc ảnh quá lâu. Hãy chọn một bản JPG nhỏ hơn.');
    });
    final w = image.naturalWidth, h = image.naturalHeight;
    if (w < 1 || h < 1) {
      throw StateError('Ảnh không có nội dung. Hãy chọn lại ảnh.');
    }
    if (w * h > maxPixels) {
      throw StateError(
          'Ảnh vượt ${maxPixels ~/ 1000000} megapixel. Hãy thu nhỏ trước khi chọn.');
    }
    final context = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
    if (context == null) {
      throw StateError(
          'Trình duyệt chưa mở được bộ xử lý ảnh. Hãy thử mở BeeHome trong Chrome.');
    }
    final crop = math.min(w, h), longest = math.max(w, h);
    int? previousWidth, previousHeight;
    for (final limit in avatar ? [112] : [2048, 1600, 1280, 960, 720]) {
      final scale = math.min(1.0, limit / longest);
      final width = avatar ? 112 : math.max(1, (w * scale).round());
      final height = avatar ? 112 : math.max(1, (h * scale).round());
      if (width == previousWidth && height == previousHeight) continue;
      previousWidth = width;
      previousHeight = height;
      canvas.width = width;
      canvas.height = height;
      context.imageSmoothingEnabled = true;
      context.imageSmoothingQuality = 'high';
      if (avatar) {
        context.drawImage(image, (w - crop) / 2, (h - crop) / 2, crop, crop, 0,
            0, width, height);
      } else {
        context.fillStyle = '#ffffff'.toJS;
        context.fillRect(0, 0, width, height);
        context.drawImage(image, 0, 0, width, height);
      }
      // Re-encode the pixels so GPS and other file metadata are not uploaded.
      if (avatar || mime == 'image/png') {
        final png = await _toBlob(canvas, 'image/png');
        if (png.size <= maxBytes) {
          return (await png.arrayBuffer().toDart).toDart.asUint8List();
        }
        if (avatar) break;
      }
      for (final quality in [0.88, 0.70]) {
        final jpg = await _toBlob(canvas, 'image/jpeg', quality);
        if (jpg.size <= maxBytes) {
          return (await jpg.arrayBuffer().toDart).toDart.asUint8List();
        }
      }
    }
    throw StateError(
        'Ảnh sau khi thu nhỏ vẫn quá lớn. Hãy cắt phần thừa, giữ đủ nội dung và chọn lại.');
  } finally {
    image.onload = null;
    image.onerror = null;
    image.removeAttribute('src');
    web.URL.revokeObjectURL(url);
    canvas.width = 0;
    canvas.height = 0;
  }
}
