import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

/// Multi-pass QR search for uploaded images and rendered PDF pages.
///
/// Small, dense codes in a screenshot can have under 2 pixels per module, so
/// the whole image is tried first, then overlapping upscaled crops, from large
/// to small. Nothing here assumes where on the ticket the code sits.
///
/// Pure Dart, so it can run in a background isolate with `compute`.
Set<String> scanQrPayloads(
  Uint8List bytes, {
  Duration budget = const Duration(seconds: 12),
}) {
  final img.Image? source;
  try {
    source = img.decodeImage(bytes);
  } catch (_) {
    return <String>{};
  }
  if (source == null) return <String>{};

  final found = <String>{}; // A Set, so repeat reads are deduplicated.
  final clock = Stopwatch()..start();
  final longSide = math.max(source.width, source.height);
  final shortSide = math.min(source.width, source.height);

  // Whole image: at most 2000 px, then up to 2x (never above 2600 px).
  final fullScales = <double>{
    math.min(1.0, 2000 / longSide),
    math.min(2.0, 2600 / longSide),
  };
  for (final scale in fullScales) {
    _tryRegion(source, scale, found);
    if (found.isNotEmpty || clock.elapsed > budget) break;
  }
  final hitOnFullImage = found.isNotEmpty;

  // Square crops with 50% overlap. Each level finishes before stopping, so a
  // second, different code of similar size is still reported as ambiguous.
  for (final fraction in const [0.6, 0.4, 0.28, 0.16]) {
    if (clock.elapsed > budget) break;
    final side = math.max(1, (shortSide * fraction).round());
    final scale = (720 / side).clamp(1.0, 4.0);
    for (final y in _offsets(source.height, side)) {
      for (final x in _offsets(source.width, side)) {
        if (clock.elapsed > budget || found.length > 1) return found;
        final crop = img.copyCrop(
          source,
          x: x,
          y: y,
          width: side,
          height: side,
        );
        _tryRegion(crop, scale, found);
      }
    }
    // After a full-image hit, one crop level is enough to look for others.
    if (hitOnFullImage || found.isNotEmpty) break;
  }
  return found;
}

/// Start positions that cover [length] with windows of [side], half overlapped.
List<int> _offsets(int length, int side) {
  if (length <= side) return const [0];
  final step = math.max(1, side ~/ 2);
  return <int>{
    for (var i = 0; i + side < length; i += step) i,
    length - side,
  }.toList();
}

/// Resizes (keeping aspect ratio), then decodes as-is and enhanced.
void _tryRegion(img.Image region, double scale, Set<String> found) {
  // Blank paper and flat colour cannot hold a code, so skip it cheaply.
  if (_isFlat(region)) return;
  final frame = scale == 1.0
      ? region
      : img.copyResize(
          region,
          width: math.max(1, (region.width * scale).round()),
          height: math.max(1, (region.height * scale).round()),
          interpolation: img.Interpolation.cubic,
        );
  final width = frame.width;
  final height = frame.height;
  final gray = Uint8List(width * height);
  var i = 0;
  for (final p in frame) {
    gray[i++] = img.getLuminanceRgb(p.r, p.g, p.b).round().clamp(0, 255);
  }

  final plain = _decode(gray, width, height);
  if (plain != null) {
    found.add(plain);
    return;
  }
  final enhanced = _decode(_enhance(gray, width, height), width, height);
  if (enhanced != null) found.add(enhanced);
}

/// True when a sparse sample of [region] shows almost no contrast.
bool _isFlat(img.Image region) {
  num low = 255, high = 0;
  for (var y = 0; y < region.height; y += 4) {
    for (var x = 0; x < region.width; x += 4) {
      final p = region.getPixel(x, y);
      final v = img.getLuminanceRgb(p.r, p.g, p.b);
      if (v < low) low = v;
      if (v > high) high = v;
      if (high - low >= 40) return false;
    }
  }
  return true;
}

/// Contrast stretch followed by a light sharpen.
Uint8List _enhance(Uint8List gray, int width, int height) {
  var low = 255, high = 0;
  for (final v in gray) {
    if (v < low) low = v;
    if (v > high) high = v;
  }
  final range = math.max(1, high - low);
  final stretched = Uint8List(gray.length);
  for (var i = 0; i < gray.length; i++) {
    stretched[i] = (((gray[i] - low) * 255 / range - 128) * 1.3 + 128)
        .round()
        .clamp(0, 255);
  }
  final out = Uint8List.fromList(stretched);
  for (var y = 1; y < height - 1; y++) {
    for (var x = 1; x < width - 1; x++) {
      final i = y * width + x;
      final edges =
          4 * stretched[i] -
          stretched[i - 1] -
          stretched[i + 1] -
          stretched[i - width] -
          stretched[i + width];
      out[i] = (stretched[i] + edges ~/ 2).clamp(0, 255);
    }
  }
  return out;
}

String? _decode(Uint8List gray, int width, int height) {
  final pixels = Int32List(gray.length);
  for (var i = 0; i < gray.length; i++) {
    pixels[i] = gray[i] * 0x010101;
  }
  try {
    final bitmap = BinaryBitmap(
      HybridBinarizer(RGBLuminanceSource(width, height, pixels)),
    );
    final value = QRCodeReader()
        .decode(bitmap, hints: DecodeHints()..put(DecodeHintType.tryHarder))
        .text
        .trim();
    return value.isEmpty ? null : value;
  } catch (_) {
    return null; // No readable code in this region.
  }
}
