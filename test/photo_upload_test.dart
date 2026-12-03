import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:beehome/features/account/prepare_photo.dart';
import 'package:flutter_test/flutter_test.dart';

const _samples = <String, String>{
  'PNG':
      'iVBORw0KGgoAAAANSUhEUgAAAFAAAACACAIAAAATTXnVAAAA4klEQVR4nO3XsQ3CQBQFQYyIHFEEjRDTKb3QgYugA9MBJOgsze2kdvBXF73l+VhPMzkffcBoBesK1hWsK1hXsK5gXcG6gnUF65Z934++YajpXrhgXcG6gnUF6wrWXb5/vt5uY+74i/e2/fxnuhduLekK1hWsK1hXsK5gXWtJ11rSFawrWFewrmBdwbrWkq61pCtYV7CuYF3BuoJ1rSVda0lXsK5gXcG6gnUF61pLutaSrmBdwbqCdQXrCtYVrJsueFnvr6NvGGq6Fy5YV7CuYF3BuoJ1BesK1hWsK1hXsG664A8ikSQI2zHEBwAAAABJRU5ErkJggg==',
  'JPEG':
      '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',
  'WebP':
      'UklGRiwBAABXRUJQVlA4ICABAACwDgCdASpQAIAAPmkokEWkIqGcatQAQAaEsYBnkoAfgBpgPxAlVW4/7uAv7fwB/APf9vAfgBmAEgAfwDVAvwD8sOcA9QAT3khZUiv4FVzL+y6HloaqOLYzDLjtMSIk3Qay9blCft7q42HqnUteNrNvcDtg0uJe/p3X7zepsxwA/u3O1l5UNi/Daa+MhEPpoAqPMuQC1jGi3k8Kk6OPNf0IQOrGZlQBq0b4J5WkD9XjifL0wKYHrkDRLbKVA1T+GO/+efvkDJolkaECq28pktxHQ4Eab3K7/L0wKYHrkDRCxSZmBfwI6XouYn65St9/JxH5Y+ij1fATYoZ739nf4Jmsjav+7cKPkMP06ADSm8snz6QbLtNNGWL1R3ztAjwgAAA=',
};

Future<List<int>> _dimensions(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      return [image.width, image.height];
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final format in _samples.keys) {
    test('Keeps the whole document for $format', () async {
      final result = await preparePickedPhoto(base64Decode(_samples[format]!));
      expect(await _dimensions(result), [80, 128]);
      expect(result.length, inInclusiveRange(32, evidenceByteLimit));
    });
  }
  test('Profile thumbnail is a square PNG within the Firestore profile limit',
      () async {
    final png =
        await preparePickedPhoto(base64Decode(_samples['JPEG']!), avatar: true);
    expect(await _dimensions(png), [112, 112]);
    expect(png.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    expect(base64Encode(png).length + 'data:image/png;base64,'.length,
        lessThanOrEqualTo(80000));
  });
  test('Empty, PDF, truncated JPEG and oversize input yield useful messages',
      () async {
    for (final entry in [
      (Uint8List(0), 'trống'),
      (Uint8List.fromList(utf8.encode('%PDF-1.5')), 'JPG'),
      (Uint8List.fromList([255, 216, 255, 0]), 'Không đọc được'),
      (Uint8List(8 * 1024 * 1024 + 1), '8 MiB'),
    ]) {
      await expectLater(
          preparePickedPhoto(entry.$1),
          throwsA(isA<StateError>()
              .having((e) => e.message, 'message', contains(entry.$2))));
    }
  });
}
