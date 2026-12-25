import 'package:test/test.dart';
import 'package:videotogif_core/videotogif_core.dart';

import 'support/frames.dart';

void main() {
  final sample = frameOf(8, List.filled(64, red));

  test('is exact for one frame', () {
    expect(estimateGifBytes([sample], 1), encodeGif([sample]).length);
  });

  test('grows linearly with the frame count', () {
    final one = estimateGifBytes([sample], 1);
    final two = estimateGifBytes([sample], 2);
    final eleven = estimateGifBytes([sample, sample], 11);
    expect(eleven - one, (two - one) * 10);
  });

  test('rejects missing input', () {
    expect(() => estimateGifBytes([], 1), throwsArgumentError);
    expect(() => estimateGifBytes([sample], 0), throwsRangeError);
  });
}
