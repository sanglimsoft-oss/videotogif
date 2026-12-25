import 'dart:typed_data';

import 'frame.dart';
import 'lzw.dart';
import 'mapping.dart';
import 'palette.dart';

const int _keep = 1;
const int _restoreBackground = 2;

/// Writes an animated GIF89a one frame at a time.
///
/// Only the latest frame is held in memory. Bytes are handed to [onBytes] as
/// soon as they are final. Each frame stores just the rectangle that changed,
/// and identical frames are merged into a longer delay.
class GifEncoder {
  /// Creates an encoder for a [width] by [height] animation.
  ///
  /// With a [palette] (at most 255 colors) all frames share it; without one
  /// each frame gets its own. [loopCount] 0 repeats forever and null plays
  /// once.
  GifEncoder({
    required this.width,
    required this.height,
    required this.onBytes,
    this.palette,
    this.dither = false,
    this.loopCount = 0,
  }) {
    if (width < 1 || height < 1 || width > 0xffff || height > 0xffff) {
      throw ArgumentError('Image size ${width}x$height is out of range.');
    }
    final shared = palette;
    if (shared != null &&
        (shared.colors.isEmpty || shared.colors.length > 255)) {
      throw ArgumentError('A shared palette needs 1 to 255 colors.');
    }
    if (loopCount != null) {
      RangeError.checkValueInInterval(loopCount!, 0, 0xffff, 'loopCount');
    }
  }

  /// Canvas width.
  final int width;

  /// Canvas height.
  final int height;

  /// Receives the file in order.
  final void Function(Uint8List bytes) onBytes;

  /// Shared palette, or null for one palette per frame.
  final GifPalette? palette;

  /// Whether Floyd-Steinberg dithering is applied.
  final bool dither;

  /// Number of repetitions; 0 is endless.
  final int? loopCount;

  _Pending? _pending;
  bool _firstHasHoles = false;
  bool _finished = false;

  /// Adds the next frame. It must have the canvas size.
  void addFrame(GifFrame frame) {
    if (_finished) throw StateError('The encoder is already finished.');
    if (frame.width != width || frame.height != height) {
      throw ArgumentError('Frame is ${frame.width}x${frame.height}, '
          'canvas is ${width}x$height.');
    }
    final table = palette ?? (PaletteBuilder()..add(frame.rgba)).build();
    final mapped = mapToPalette(frame, table, dither: dither);
    final previous = _pending;
    if (previous == null) {
      _firstHasHoles = mapped.colors.contains(transparentPixel);
      _writeHeader();
      _pending = _Pending(mapped, table, _blank(), _full, frame.delayCs);
      return;
    }

    var before = previous.mapped.colors;
    var clears = false;
    for (var i = 0; i < before.length && !clears; i++) {
      clears =
          mapped.colors[i] == transparentPixel && before[i] != transparentPixel;
    }
    if (clears) {
      // Pixels can only be erased by disposing of the frame underneath.
      previous
        ..rect = _full
        ..disposal = _restoreBackground;
      before = _blank();
    }
    var rect = _changedRect(before, mapped.colors);
    if (rect == null) {
      if (!clears && previous.delayCs + frame.delayCs <= 0xffff) {
        previous.delayCs += frame.delayCs;
        return;
      }
      rect = const _Rect(0, 0, 1, 1);
    }
    _writeFrame(previous);
    _pending = _Pending(mapped, table, before, rect, frame.delayCs);
  }

  /// Writes the last frame and the trailer.
  void finish() {
    if (_finished) throw StateError('The encoder is already finished.');
    final last = _pending;
    if (last == null) throw StateError('No frame was added.');
    if (_firstHasHoles) {
      // Otherwise the last picture shows through when the animation restarts.
      last
        ..rect = _full
        ..disposal = _restoreBackground;
    }
    _writeFrame(last);
    onBytes(Uint8List.fromList(const [0x3b]));
    _pending = null;
    _finished = true;
  }

  _Rect get _full => _Rect(0, 0, width, height);

  Int32List _blank() =>
      Int32List(width * height)..fillRange(0, width * height, transparentPixel);

  _Rect? _changedRect(Int32List before, Int32List after) {
    var left = width, top = height, right = -1, bottom = -1;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final i = y * width + x;
        if (before[i] == after[i]) continue;
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        bottom = y;
      }
    }
    if (right < 0) return null;
    return _Rect(left, top, right - left + 1, bottom - top + 1);
  }

  void _writeHeader() {
    final out = BytesBuilder()..add('GIF89a'.codeUnits);
    final shared = palette;
    final bits = shared == null ? 1 : _tableBits(shared);
    out
      ..add(_word(width))
      ..add(_word(height))
      ..add([(shared == null ? 0 : 0x80) | 0x70 | (bits - 1), 0, 0]);
    if (shared != null) out.add(_colorTable(shared));
    final loops = loopCount;
    if (loops != null) {
      out
        ..add(const [0x21, 0xff, 11])
        ..add('NETSCAPE2.0'.codeUnits)
        ..add([3, 1, ..._word(loops), 0]);
    }
    onBytes(out.takeBytes());
  }

  void _writeFrame(_Pending frame) {
    final table = frame.palette;
    final transparentIndex = table.colors.length;
    final bits = _tableBits(table);
    final rect = frame.rect;
    final pixels = Uint8List(rect.width * rect.height);
    var out = 0;
    for (var y = rect.top; y < rect.top + rect.height; y++) {
      for (var x = rect.left; x < rect.left + rect.width; x++) {
        final i = y * width + x;
        final color = frame.mapped.colors[i];
        pixels[out++] = color == transparentPixel || color == frame.before[i]
            ? transparentIndex
            : frame.mapped.indices[i];
      }
    }
    final local = palette == null;
    final minCodeSize = bits < 2 ? 2 : bits;
    final bytes = BytesBuilder()
      ..add([0x21, 0xf9, 4, frame.disposal << 2 | 1])
      ..add(_word(frame.delayCs))
      ..add([transparentIndex, 0, 0x2c])
      ..add(_word(rect.left))
      ..add(_word(rect.top))
      ..add(_word(rect.width))
      ..add(_word(rect.height))
      ..addByte(local ? 0x80 | (bits - 1) : 0);
    if (local) bytes.add(_colorTable(table));
    bytes.addByte(minCodeSize);
    final data = lzwEncode(pixels, minCodeSize);
    for (var at = 0; at < data.length; at += 255) {
      final end = at + 255 < data.length ? at + 255 : data.length;
      bytes
        ..addByte(end - at)
        ..add(Uint8List.sublistView(data, at, end));
    }
    bytes.addByte(0);
    onBytes(bytes.takeBytes());
  }

  /// Bits needed for the colors plus the transparent entry.
  int _tableBits(GifPalette table) {
    var bits = 1;
    while (1 << bits < table.colors.length + 1) {
      bits++;
    }
    return bits;
  }

  Uint8List _colorTable(GifPalette table) {
    final bytes = Uint8List((1 << _tableBits(table)) * 3);
    for (var i = 0; i < table.colors.length; i++) {
      final color = table.colors[i];
      bytes[i * 3] = color >> 16;
      bytes[i * 3 + 1] = color >> 8 & 0xff;
      bytes[i * 3 + 2] = color & 0xff;
    }
    return bytes;
  }

  List<int> _word(int value) => [value & 0xff, value >> 8];
}

/// Encodes a short list of equally sized [frames] into one byte array.
Uint8List encodeGif(
  List<GifFrame> frames, {
  GifPalette? palette,
  bool dither = false,
  int? loopCount = 0,
}) {
  if (frames.isEmpty) throw ArgumentError('At least one frame is required.');
  final out = BytesBuilder();
  final encoder = GifEncoder(
    width: frames.first.width,
    height: frames.first.height,
    onBytes: out.add,
    palette: palette,
    dither: dither,
    loopCount: loopCount,
  );
  frames.forEach(encoder.addFrame);
  encoder.finish();
  return out.takeBytes();
}

class _Rect {
  const _Rect(this.left, this.top, this.width, this.height);

  final int left;
  final int top;
  final int width;
  final int height;
}

class _Pending {
  _Pending(this.mapped, this.palette, this.before, this.rect, this.delayCs);

  final MappedFrame mapped;
  final GifPalette palette;

  /// What is on the canvas when this frame is drawn.
  final Int32List before;
  _Rect rect;
  int delayCs;
  int disposal = _keep;
}
