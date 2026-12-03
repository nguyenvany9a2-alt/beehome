import 'package:flutter/services.dart';

const _channel = MethodChannel('beehome/photo');

Future<Uint8List?> pickPhoto({bool camera = false}) async {
  try {
    return await _channel
        .invokeMethod<Uint8List>(camera ? 'capture' : 'choose');
  } on PlatformException catch (error) {
    throw StateError(error.message ??
        'Không đọc được ảnh. Hãy chọn lại một ảnh JPG hoặc PNG trên thiết bị.');
  }
}

Future<void> openMapAttribution() => _channel.invokeMethod<void>('attribution');
