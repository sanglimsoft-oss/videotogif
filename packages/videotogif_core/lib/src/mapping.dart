import 'dart:typed_data';

import 'frame.dart';
import 'palette.dart';

/// Marks a transparent pixel in [MappedFrame].
const int transparentPixel = -1;

/// A frame reduced to palette colors.
class MappedFrame {
  MappedFrame(this.indices, this.colors);

  /// Palette index per pixel; meaningless where the pixel is transparent.
  final Uint8List indices;

  /// Displayed `0xRRGGBB` per pixel, or [transparentPixel].
  final Int32List colors;
}

/// Maps [frame] onto [palette], with Floyd-Steinberg dithering if [dither].
MappedFrame mapToPalette(GifFrame frame, GifPalette palette,
    {bool dither = false}) {
  final width = frame.width;
  final pixels = width * frame.height;
  final rgba = frame.rgba;
  final indices = Uint8List(pixels);
  final colors = Int32List(pixels);
  // Errors are kept in sixteenths, with a spare column on either side.
  var current = Int32List((width + 2) * 3);
  var next = Int32List((width + 2) * 3);
  for (var y = 0; y < frame.height; y++) {
    for (var x = 0; x < width; x++) {
      final p = y * width + x;
      if (rgba[p * 4 + 3] < alphaThreshold) {
        colors[p] = transparentPixel;
        continue;
      }
      var r = rgba[p * 4], g = rgba[p * 4 + 1], b = rgba[p * 4 + 2];
      final e = (x + 1) * 3;
      if (dither) {
        r = (r + (current[e] / 16).round()).clamp(0, 255);
        g = (g + (current[e + 1] / 16).round()).clamp(0, 255);
        b = (b + (current[e + 2] / 16).round()).clamp(0, 255);
      }
      final index = palette.nearest(r, g, b);
      final color = palette.colors[index];
      indices[p] = index;
      colors[p] = color;
      if (!dither) continue;
      final error = [
        r - (color >> 16),
        g - (color >> 8 & 0xff),
        b - (color & 0xff),
      ];
      for (var c = 0; c < 3; c++) {
        current[e + 3 + c] += error[c] * 7;
        next[e - 3 + c] += error[c] * 3;
        next[e + c] += error[c] * 5;
        next[e + 3 + c] += error[c];
      }
    }
    final spare = current;
    current = next;
    next = spare..fillRange(0, spare.length, 0);
  }
  return MappedFrame(indices, colors);
}
