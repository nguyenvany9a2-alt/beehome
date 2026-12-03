import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

Future<Uint8List?> pickPhoto({bool camera = false}) {
  final result = Completer<Uint8List?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/jpeg,image/png,image/webp,.jpg,.jpeg,.png,.webp';
  if (camera) input.setAttribute('capture', 'environment');
  input.style.display = 'none';
  web.document.body?.appendChild(input);

  Future<void> readSelection() async {
    try {
      final file = input.files?.item(0);
      if (file == null) {
        if (!result.isCompleted) result.complete(null);
        return;
      }
      if (file.size > 8 * 1024 * 1024) {
        throw StateError(
            'Tệp vượt 8 MiB. Hãy xuất một bản JPG nhỏ hơn rồi chọn lại.');
      }
      final buffer = await file.arrayBuffer().toDart;
      if (!result.isCompleted) result.complete(buffer.toDart.asUint8List());
    } catch (e) {
      if (!result.isCompleted) {
        result.completeError(e is StateError
            ? e
            : StateError(
                'Không đọc được tệp trên thiết bị. Hãy lưu ảnh vào máy rồi chọn lại.'));
      }
    }
  }

  void cancel() {
    if (!result.isCompleted) result.complete(null);
  }

  final onCancel = ((web.Event _) => cancel()).toJS;
  input.addEventListener('cancel', onCancel);
  input.onchange = ((web.Event _) {
    unawaited(readSelection());
  }).toJS;

  // Older embedded browsers may only return focus when the picker is closed.
  final legacy = !input.hasProperty('oncancel'.toJS).toDart;
  Timer? cancelDelay;
  final onFocus = ((web.Event _) {
    cancelDelay?.cancel();
    cancelDelay = Timer(const Duration(seconds: 1), () {
      if (input.files?.item(0) == null) cancel();
    });
  }).toJS;
  if (legacy) web.window.addEventListener('focus', onFocus);
  input.click();
  return result.future.whenComplete(() {
    cancelDelay?.cancel();
    if (legacy) web.window.removeEventListener('focus', onFocus);
    input.removeEventListener('cancel', onCancel);
    input.remove();
  });
}

void openMapAttribution() {
  web.window.open('https://www.openstreetmap.org/copyright', '_blank',
      'noopener,noreferrer');
}
