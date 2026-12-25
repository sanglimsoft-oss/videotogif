import 'encoder.dart';
import 'frame.dart';
import 'palette.dart';

/// Estimates the file size of [frameCount] frames from a few [samples].
///
/// Each sample is encoded as a full picture, so footage with a still
/// background usually ends up smaller than the estimate.
int estimateGifBytes(
  List<GifFrame> samples,
  int frameCount, {
  GifPalette? palette,
  bool dither = false,
}) {
  if (samples.isEmpty) throw ArgumentError('At least one sample is required.');
  RangeError.checkValueInInterval(frameCount, 1, 1 << 20, 'frameCount');
  var frames = 0;
  var header = 0;
  for (final sample in samples) {
    var chunk = 0;
    final encoder = GifEncoder(
      width: sample.width,
      height: sample.height,
      palette: palette,
      dither: dither,
      // Chunk 0 is the header, 1 the frame, 2 the trailer.
      onBytes: (bytes) {
        if (chunk == 0) header = bytes.length;
        if (chunk == 1) frames += bytes.length;
        chunk++;
      },
    );
    encoder
      ..addFrame(sample)
      ..finish();
  }
  return header + (frames / samples.length * frameCount).round() + 1;
}
