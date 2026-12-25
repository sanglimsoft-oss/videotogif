import 'dart:typed_data';

/// One decoded image block and the canvas right after drawing it.
class DecodedFrame {
  DecodedFrame(this.left, this.top, this.width, this.height, this.delayCs,
      this.disposal, this.localTable, this.canvas);

  final int left, top, width, height, delayCs, disposal;
  final bool localTable;

  /// `0xRRGGBB` per pixel, -1 where transparent.
  final List<int> canvas;
}

class DecodedGif {
  DecodedGif(this.width, this.height, this.loopCount, this.frames);

  final int width, height;
  final int? loopCount;
  final List<DecodedFrame> frames;
}

/// A minimal GIF89a reader for tests, without interlacing.
DecodedGif decodeGif(Uint8List bytes) {
  var at = 0;
  int byte() => bytes[at++];
  int word() => byte() | byte() << 8;
  List<int> table(int bits) =>
      [for (var i = 0; i < 1 << bits; i++) byte() << 16 | byte() << 8 | byte()];
  Uint8List blocks() {
    final out = BytesBuilder();
    for (var n = byte(); n != 0; n = byte()) {
      out.add(bytes.sublist(at, at + n));
      at += n;
    }
    return out.takeBytes();
  }

  if (String.fromCharCodes(bytes.sublist(0, 6)) != 'GIF89a') {
    throw const FormatException('Not a GIF89a file');
  }
  at = 6;
  final width = word(), height = word(), packed = byte();
  at += 2;
  final global = packed & 0x80 != 0 ? table((packed & 7) + 1) : null;
  final canvas = List<int>.filled(width * height, -1);
  final frames = <DecodedFrame>[];
  int? loops;
  var delay = 0, disposal = 0;
  int? transparent;
  while (true) {
    final kind = byte();
    if (kind == 0x3b) break;
    if (kind == 0x21) {
      final label = byte();
      if (label == 0xf9) {
        final data = blocks();
        disposal = data[0] >> 2 & 7;
        delay = data[1] | data[2] << 8;
        transparent = data[0] & 1 != 0 ? data[3] : null;
      } else {
        final data = blocks();
        if (label == 0xff) loops = data[12] | data[13] << 8;
      }
      continue;
    }
    if (kind != 0x2c) throw FormatException('Unknown block $kind');
    final left = word(), top = word(), w = word(), h = word(), flags = byte();
    final colors = flags & 0x80 != 0 ? table((flags & 7) + 1) : global!;
    final minCodeSize = byte();
    final pixels = lzwDecode(blocks(), minCodeSize);
    if (pixels.length != w * h) {
      throw FormatException('Got ${pixels.length} pixels, expected ${w * h}');
    }
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final index = pixels[y * w + x];
        if (index != transparent) {
          canvas[(top + y) * width + left + x] = colors[index];
        }
      }
    }
    frames.add(DecodedFrame(
        left, top, w, h, delay, disposal, flags & 0x80 != 0, List.of(canvas)));
    if (disposal == 2) {
      for (var y = top; y < top + h; y++) {
        canvas.fillRange(y * width + left, y * width + left + w, -1);
      }
    }
  }
  if (at != bytes.length) throw const FormatException('Data after trailer');
  return DecodedGif(width, height, loops, frames);
}

List<int> lzwDecode(Uint8List data, int minCodeSize) {
  final clear = 1 << minCodeSize;
  final out = <int>[];
  var table = <List<int>>[];
  var codeSize = 0, bit = 0;
  List<int>? previous;
  void reset() {
    table = [
      for (var i = 0; i < clear; i++) [i],
      <int>[],
      <int>[],
    ];
    codeSize = minCodeSize + 1;
    previous = null;
  }

  reset();
  while (true) {
    var code = 0;
    for (var i = 0; i < codeSize; i++, bit++) {
      code |= (data[bit >> 3] >> (bit & 7) & 1) << i;
    }
    if (code == clear) {
      reset();
      continue;
    }
    if (code == clear + 1) return out;
    final last = previous;
    final List<int> entry;
    if (code < table.length) {
      entry = table[code];
    } else if (code == table.length && last != null) {
      entry = [...last, last.first];
    } else {
      throw FormatException('Bad code $code');
    }
    out.addAll(entry);
    if (last != null && table.length < 4096) {
      table.add([...last, entry.first]);
      if (table.length == 1 << codeSize && codeSize < 12) codeSize++;
    }
    previous = entry;
  }
}
