import 'dart:io';

import 'package:alasad_app/admin/uploads.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('photos become upright JPGs, at most 2048 px, transparency on white', () {
    final dir = Directory.systemTemp.createTempSync('jpg');
    final src = img.Image(width: 3000, height: 1500, numChannels: 4);
    img.fill(src, color: img.ColorRgba8(0, 0, 0, 0));
    img.fillRect(src, x1: 0, y1: 0, x2: 1499, y2: 1499, color: img.ColorRgba8(209, 118, 0, 255));
    final path = '${dir.path}/logo.png';
    File(path).writeAsBytesSync(img.encodePng(src));

    final bytes = encodePhotoJpeg((path, Uploads.photoMaxSide, Uploads.photoQuality))!;
    final out = img.decodeJpg(bytes)!;
    expect([bytes[0], bytes[1]], [0xFF, 0xD8]);
    expect(out.width, 2048);
    expect(out.height, 1024);
    final corner = out.getPixel(2000, 1000);
    expect(corner.r, greaterThan(245));
    expect(corner.g, greaterThan(245));
    final gold = out.getPixel(100, 100);
    expect(gold.r, closeTo(209, 8));
  });

  test('small photos are not enlarged', () {
    final dir = Directory.systemTemp.createTempSync('jpg');
    final path = '${dir.path}/small.png';
    File(path).writeAsBytesSync(img.encodePng(img.Image(width: 400, height: 300)));
    final out = img.decodeJpg(encodePhotoJpeg((path, 2048, 85))!)!;
    expect(out.width, 400);
  });
}
