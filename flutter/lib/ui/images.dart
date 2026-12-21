// Picking and preparing images for upload (avatars, cloth, background), like the web
// frontend's lib/image.ts: avatars are centre-cropped to a square, other images scaled
// down. Everything is sent as PNG (dart:ui encodes PNG only; the backend takes it).
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';

const _images = XTypeGroup(label: '图片', extensions: ['png', 'jpg', 'jpeg', 'webp']);

/// Ask for an image file; null if cancelled.
Future<Uint8List?> pickImage() async {
  final f = await openFile(acceptedTypeGroups: const [_images]);
  return f?.readAsBytes();
}

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

Future<Uint8List> _encode(ui.Image src, ui.Rect from, int w, int h) async {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawImageRect(src, from, ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), ui.Paint()..filterQuality = ui.FilterQuality.high);
  final img = await rec.endRecording().toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// Centre-crop to 1:1 and scale to `size` px.
Future<Uint8List> squareAvatar(Uint8List bytes, {int size = 256}) async {
  final img = await _decode(bytes);
  final side = (img.width < img.height ? img.width : img.height).toDouble();
  final from = ui.Rect.fromLTWH((img.width - side) / 2, (img.height - side) / 2, side, side);
  return _encode(img, from, size, size);
}

/// Scale down so the longer side is at most `max` px.
Future<Uint8List> scaledImage(Uint8List bytes, {int max = 1920}) async {
  final img = await _decode(bytes);
  final longer = img.width > img.height ? img.width : img.height;
  final k = longer > max ? max / longer : 1.0;
  return _encode(img, ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), (img.width * k).round(), (img.height * k).round());
}
