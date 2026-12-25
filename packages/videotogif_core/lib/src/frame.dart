import 'dart:typed_data';

/// Pixels with an alpha below this value are stored as fully transparent.
const int alphaThreshold = 128;

/// One picture of an animation.
class GifFrame {
  /// Wraps [rgba] (four bytes per pixel, row by row) without copying it.
  GifFrame({
    required this.rgba,
    required this.width,
    required this.height,
    this.delayCs = 10,
  }) {
    if (width < 1 || height < 1 || width > 0xffff || height > 0xffff) {
      throw ArgumentError('Frame size ${width}x$height is out of range.');
    }
    if (rgba.length != width * height * 4) {
      throw ArgumentError.value(
          rgba.length, 'rgba.length', 'Expected ${width * height * 4} bytes');
    }
    RangeError.checkValueInInterval(delayCs, 0, 0xffff, 'delayCs');
  }

  /// Pixel data in RGBA order.
  final Uint8List rgba;

  /// Width in pixels.
  final int width;

  /// Height in pixels.
  final int height;

  /// Display time in hundredths of a second.
  final int delayCs;
}
