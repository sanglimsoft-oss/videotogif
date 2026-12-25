import 'dart:typed_data';

import 'frame.dart';

/// A list of up to 256 colors, each as `0xRRGGBB`.
class GifPalette {
  /// Copies [colors].
  GifPalette(Iterable<int> colors) : colors = List.unmodifiable(colors) {
    if (this.colors.length > 256) {
      throw ArgumentError('A palette holds at most 256 colors.');
    }
    for (final color in this.colors) {
      RangeError.checkValueInInterval(color, 0, 0xffffff, 'color');
    }
  }

  /// The colors in table order.
  final List<int> colors;

  final Map<int, int> _cache = {};

  /// Index of the color closest to the given channels.
  int nearest(int r, int g, int b) {
    if (colors.isEmpty) throw StateError('The palette is empty.');
    final key = r << 16 | g << 8 | b;
    final cached = _cache[key];
    if (cached != null) return cached;
    var best = 0;
    var bestDistance = 1 << 30;
    for (var i = 0; i < colors.length; i++) {
      final color = colors[i];
      final dr = r - (color >> 16);
      final dg = g - (color >> 8 & 0xff);
      final db = b - (color & 0xff);
      final distance = dr * dr + dg * dg + db * db;
      if (distance < bestDistance) {
        best = i;
        bestDistance = distance;
      }
    }
    // Bounded so that long animations do not grow without limit.
    if (_cache.length >= 1 << 16) _cache.clear();
    return _cache[key] = best;
  }
}

/// Collects colors from any number of frames and reduces them by median cut.
///
/// Memory use is constant: colors are grouped into 32 levels per channel and
/// each group is represented by the average of its pixels.
class PaletteBuilder {
  static const int _bins = 1 << 15;

  final Uint32List _count = Uint32List(_bins);
  final Float64List _red = Float64List(_bins);
  final Float64List _green = Float64List(_bins);
  final Float64List _blue = Float64List(_bins);

  /// Adds the opaque pixels of [rgba].
  void add(Uint8List rgba) {
    if (rgba.length % 4 != 0) {
      throw ArgumentError.value(rgba.length, 'rgba.length', 'Not RGBA data');
    }
    for (var i = 0; i < rgba.length; i += 4) {
      if (rgba[i + 3] < alphaThreshold) continue;
      final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
      final bin = (r >> 3) << 10 | (g >> 3) << 5 | b >> 3;
      _count[bin]++;
      _red[bin] += r;
      _green[bin] += g;
      _blue[bin] += b;
    }
  }

  /// Builds a palette of at most [maxColors] colors.
  ///
  /// The default leaves one table slot free for the transparent index that
  /// the encoder needs.
  GifPalette build({int maxColors = 255}) {
    RangeError.checkValueInInterval(maxColors, 1, 256, 'maxColors');
    final entries = <_Entry>[
      for (var i = 0; i < _bins; i++)
        if (_count[i] > 0)
          _Entry([
            (_red[i] / _count[i]).round(),
            (_green[i] / _count[i]).round(),
            (_blue[i] / _count[i]).round(),
          ], _count[i]),
    ];
    if (entries.isEmpty) return GifPalette(const []);
    final boxes = [_Box(entries)];
    while (boxes.length < maxColors) {
      var target = -1;
      var score = 0;
      for (var i = 0; i < boxes.length; i++) {
        if (boxes[i].score > score) {
          target = i;
          score = boxes[i].score;
        }
      }
      if (target < 0) break;
      boxes.addAll(boxes.removeAt(target).split());
    }
    return GifPalette(boxes.map((box) => box.average));
  }
}

class _Entry {
  _Entry(this.channels, this.count);

  final List<int> channels;
  final int count;
}

class _Box {
  _Box(this.entries) {
    for (var channel = 0; channel < 3; channel++) {
      var low = 255, high = 0;
      for (final entry in entries) {
        final value = entry.channels[channel];
        if (value < low) low = value;
        if (value > high) high = value;
      }
      if (high - low > range) {
        range = high - low;
        widest = channel;
      }
    }
    for (final entry in entries) {
      weight += entry.count;
    }
  }

  final List<_Entry> entries;
  int range = 0;
  int widest = 0;
  int weight = 0;

  int get score => entries.length < 2 ? 0 : (range + 1) * weight;

  List<_Box> split() {
    entries.sort((a, b) => a.channels[widest] - b.channels[widest]);
    var seen = 0;
    var cut = 0;
    while (cut < entries.length - 1 && seen * 2 < weight) {
      seen += entries[cut++].count;
    }
    return [_Box(entries.sublist(0, cut)), _Box(entries.sublist(cut))];
  }

  int get average {
    final sum = [0, 0, 0];
    for (final entry in entries) {
      for (var channel = 0; channel < 3; channel++) {
        sum[channel] += entry.channels[channel] * entry.count;
      }
    }
    return (sum[0] / weight).round() << 16 |
        (sum[1] / weight).round() << 8 |
        (sum[2] / weight).round();
  }
}
