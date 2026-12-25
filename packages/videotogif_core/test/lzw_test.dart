import 'dart:math';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:videotogif_core/src/lzw.dart';

import 'support/gif_decoder.dart';

void main() {
  void roundTrip(List<int> values, int minCodeSize) {
    final encoded = lzwEncode(Uint8List.fromList(values), minCodeSize);
    expect(lzwDecode(encoded, minCodeSize), values);
  }

  test('matches a hand-packed stream', () {
    // 3-bit codes: clear(4), 0, end(5) = 100 000 101 from the low bit.
    expect(lzwEncode(Uint8List.fromList([0]), 2), [0x44, 0x01]);
  });

  test('round trips every short length across the width changes', () {
    final random = Random(1);
    for (var length = 0; length <= 300; length++) {
      roundTrip([for (var i = 0; i < length; i++) random.nextInt(4)], 2);
    }
  });

  test('round trips data that fills the table more than once', () {
    final random = Random(2);
    roundTrip([for (var i = 0; i < 30000; i++) random.nextInt(256)], 8);
    roundTrip(List.filled(20000, 7), 8);
  });

  test('rejects values above the code size', () {
    expect(() => lzwEncode(Uint8List.fromList([4]), 2), throwsArgumentError);
    expect(() => lzwEncode(Uint8List(1), 1), throwsRangeError);
  });
}
