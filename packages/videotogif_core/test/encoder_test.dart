import 'dart:math';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:videotogif_core/videotogif_core.dart';

import 'support/frames.dart';
import 'support/gif_decoder.dart';

void main() {
  test('round trips pixels, delay, size and endless loop', () {
    final gif = decodeGif(encodeGif([
      frameOf(2, [red, green, blue, white], delayCs: 7),
    ]));
    expect((gif.width, gif.height, gif.loopCount), (2, 2, 0));
    expect(gif.frames.single.delayCs, 7);
    expect(gif.frames.single.canvas, [red, green, blue, white]);
  });

  test('stores only the changed area', () {
    final gif = decodeGif(encodeGif([
      frameOf(3, List.filled(9, red)),
      frameOf(3, [red, red, red, red, red, blue, red, red, blue]),
    ]));
    final second = gif.frames[1];
    expect(
        (second.left, second.top, second.width, second.height), (2, 1, 1, 2));
    expect(second.canvas, [red, red, red, red, red, blue, red, red, blue]);
  });

  test('merges identical frames into one delay', () {
    final same = frameOf(2, [red, blue], delayCs: 4);
    final gif = decodeGif(encodeGif([same, same, same]));
    expect(gif.frames.single.delayCs, 12);
  });

  test('a merged delay that would overflow starts a new frame', () {
    final long = frameOf(2, [red, blue], delayCs: 40000);
    final gif = decodeGif(encodeGif([long, long]));
    expect(gif.frames.map((f) => f.delayCs), [40000, 40000]);
    expect(gif.frames[1].canvas, [red, blue]);
  });

  test('erases pixels that become transparent and restarts cleanly', () {
    final gif = decodeGif(encodeGif([
      frameOf(3, [-1, red, red]),
      frameOf(3, [blue, -1, red]),
      frameOf(3, [blue, green, red]),
    ]));
    expect(gif.frames.map((f) => f.canvas), [
      [-1, red, red],
      [blue, -1, red],
      [blue, green, red],
    ]);
    expect(gif.frames.map((f) => f.disposal), [2, 1, 2]);
  });

  test('uses local tables without a palette and a global one with it', () {
    final frames = [
      frameOf(2, [red, red]),
      frameOf(2, [blue, blue])
    ];
    expect(
        decodeGif(encodeGif(frames)).frames.every((f) => f.localTable), isTrue);
    final shared = decodeGif(
        encodeGif(frames, palette: GifPalette([red, blue]), loopCount: null));
    expect(shared.frames.any((f) => f.localTable), isFalse);
    expect(shared.loopCount, isNull);
    expect(shared.frames[1].canvas, [blue, blue]);
  });

  test('round trips noisy animated frames', () {
    final random = Random(3);
    const colors = [red, green, blue, white, -1];
    final pictures = [
      for (var f = 0; f < 5; f++)
        [for (var i = 0; i < 4096; i++) colors[random.nextInt(5)]],
    ];
    final gif =
        decodeGif(encodeGif([for (final p in pictures) frameOf(64, p)]));
    expect(gif.frames.map((f) => f.canvas), pictures);
  });

  test('emits bytes as frames arrive', () {
    final chunks = <Uint8List>[];
    final encoder =
        GifEncoder(width: 1, height: 1, onBytes: chunks.add, dither: true);
    encoder.addFrame(frameOf(1, [red]));
    expect(chunks, hasLength(1));
    encoder.addFrame(frameOf(1, [blue]));
    expect(chunks, hasLength(2));
    encoder.finish();
    expect(chunks.last, [0x3b]);
  });

  test('rejects misuse', () {
    GifEncoder make() => GifEncoder(width: 2, height: 1, onBytes: (_) {});
    expect(() => make().finish(), throwsStateError);
    expect(() => make().addFrame(frameOf(1, [red])), throwsArgumentError);
    final done = make()
      ..addFrame(frameOf(2, [red, red]))
      ..finish();
    expect(() => done.addFrame(frameOf(2, [red, red])), throwsStateError);
    expect(done.finish, throwsStateError);
    expect(() => encodeGif([]), throwsArgumentError);
    expect(
        () => encodeGif([
              frameOf(1, [red])
            ], palette: GifPalette(const [])),
        throwsArgumentError);
    expect(() => GifEncoder(width: 0, height: 1, onBytes: (_) {}),
        throwsArgumentError);
    expect(() => GifFrame(rgba: Uint8List(3), width: 1, height: 1),
        throwsArgumentError);
    expect(() => frameOf(1, [red], delayCs: 65536), throwsRangeError);
  });
}
