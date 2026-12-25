import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:videotogif_core/videotogif_core.dart';
import 'package:videotogif_core/src/mapping.dart';

import 'support/frames.dart';

void main() {
  test('keeps few colors exactly and ignores transparent pixels', () {
    final palette = (PaletteBuilder()
          ..add(frameOf(4, [red, green, blue, -1]).rgba))
        .build();
    expect(palette.colors, unorderedEquals([red, green, blue]));
  });

  test('median cut averages by pixel weight', () {
    final builder = PaletteBuilder()
      ..add(frameOf(4, [0x000000, 0x000000, 0x000000, 0x404040]).rgba);
    // (3 * 0 + 1 * 64) / 4 = 16.
    expect(builder.build(maxColors: 1).colors, [0x101010]);
  });

  test('never exceeds the requested size', () {
    final builder = PaletteBuilder()
      ..add(frameOf(32, [
        for (var i = 0; i < 1024; i++) (i & 31) << 19 | (i >> 5) << 11
      ]).rgba);
    expect(builder.build().colors, hasLength(255));
    expect(builder.build(maxColors: 16).colors, hasLength(16));
  });

  test('empty input and invalid arguments', () {
    expect(PaletteBuilder().build().colors, isEmpty);
    expect(() => PaletteBuilder().add(Uint8List(3)), throwsArgumentError);
    expect(() => PaletteBuilder().build(maxColors: 257), throwsRangeError);
    expect(() => GifPalette([0x1000000]), throwsRangeError);
    expect(() => GifPalette(const []).nearest(0, 0, 0), throwsStateError);
  });

  test('picks the nearest color', () {
    final palette = GifPalette([0x000000, white]);
    expect(palette.nearest(100, 100, 100), 0);
    expect(palette.nearest(200, 200, 200), 1);
  });

  test('dithering mixes colors to keep the average', () {
    final gray = frameOf(16, List.filled(256, 0x404040));
    final palette = GifPalette([0x000000, white]);
    final flat = mapToPalette(gray, palette);
    final mixed = mapToPalette(gray, palette, dither: true);
    expect(flat.colors.where((c) => c == white), isEmpty);
    // A quarter gray should light about 64 of the 256 pixels.
    expect(
        mixed.colors.where((c) => c == white).length, inInclusiveRange(54, 74));
  });
}
