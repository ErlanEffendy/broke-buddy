import 'dart:typed_data';

import 'package:broke_buddy/data/attachment_processor.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _makeGradientPng(int width, int height) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixelRgb(
        x,
        y,
        (x * 7 + y * 3) % 256,
        (x * 3 + y * 11) % 256,
        (x + y * 5) % 256,
      );
    }
  }
  return img.encodeBmp(image);
}

void main() {
  test('compresses landscape images to a bounded JPEG', () {
    final input = _makeGradientPng(1200, 800);
    final result = compressImageBytes(
      input,
      maxDimension: 600,
      quality: 75,
    );
    expect(result.width, 600);
    expect(result.height, 400);
    expect(result.bytes.length, greaterThan(2));
    expect(result.bytes[0], 0xFF);
    expect(result.bytes[1], 0xD8);
    expect(result.bytes.length, lessThan(input.length));
  });

  test('keeps portrait aspect ratio when resizing', () {
    final input = _makeGradientPng(400, 800);
    final result = compressImageBytes(input, maxDimension: 400);
    expect(result.width, 200);
    expect(result.height, 400);
  });

  test('invalid image bytes fail with a stable error code', () {
    expect(
      () => compressImageBytes(Uint8List.fromList([1, 2, 3, 4])),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', 'attachmentCompressFailed'),
      ),
    );
  });
}
