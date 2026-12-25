import 'dart:typed_data';

import 'package:videotogif_core/videotogif_core.dart';

/// Builds a frame from `0xRRGGBB` pixels; -1 is transparent.
GifFrame frameOf(int width, List<int> pixels, {int delayCs = 10}) {
  final rgba = Uint8List(pixels.length * 4);
  for (var i = 0; i < pixels.length; i++) {
    final color = pixels[i];
    if (color < 0) continue;
    rgba.setAll(i * 4, [color >> 16, color >> 8 & 0xff, color & 0xff, 255]);
  }
  return GifFrame(
      rgba: rgba,
      width: width,
      height: pixels.length ~/ width,
      delayCs: delayCs);
}

const red = 0xff0000, green = 0x00ff00, blue = 0x0000ff, white = 0xffffff;
