import 'dart:typed_data';

const int _maxCodes = 4096;

/// Compresses palette [indices] into the GIF flavour of LZW.
///
/// Every index must be below `1 << minCodeSize`.
Uint8List lzwEncode(Uint8List indices, int minCodeSize) {
  RangeError.checkValueInInterval(minCodeSize, 2, 8, 'minCodeSize');
  final clear = 1 << minCodeSize;
  final end = clear + 1;
  final out = BytesBuilder();
  final table = <int, int>{};
  var codeSize = minCodeSize + 1;
  var nextCode = end + 1;
  var bits = 0;
  var bitCount = 0;

  void emit(int code) {
    bits |= code << bitCount;
    bitCount += codeSize;
    while (bitCount >= 8) {
      out.addByte(bits & 0xff);
      bits >>= 8;
      bitCount -= 8;
    }
  }

  emit(clear);
  var prefix = -1;
  for (final value in indices) {
    if (value >= clear) {
      throw ArgumentError.value(value, 'indices', 'Above the code size');
    }
    if (prefix < 0) {
      prefix = value;
      continue;
    }
    final key = prefix << 8 | value;
    final code = table[key];
    if (code != null) {
      prefix = code;
      continue;
    }
    emit(prefix);
    if (nextCode < _maxCodes) {
      table[key] = nextCode;
      if (nextCode == 1 << codeSize) codeSize++;
      nextCode++;
    } else {
      emit(clear);
      table.clear();
      codeSize = minCodeSize + 1;
      nextCode = end + 1;
    }
    prefix = value;
  }
  if (prefix >= 0) {
    emit(prefix);
    // The decoder adds one more entry after that code and may widen.
    if (nextCode == 1 << codeSize && codeSize < 12) codeSize++;
  }
  emit(end);
  if (bitCount > 0) out.addByte(bits & 0xff);
  return out.takeBytes();
}
