/// Longest animation that [planFrames] produces.
const Duration maxGifDuration = Duration(seconds: 15);

/// Highest frame rate; many viewers slow down delays under 2/100 s.
const int maxFps = 50;

/// Which source pictures to extract and how long to show each.
class FramePlan {
  /// Creates a plan from matching lists.
  FramePlan(List<Duration> sourceTimes, List<int> delaysCs)
      : sourceTimes = List.unmodifiable(sourceTimes),
        delaysCs = List.unmodifiable(delaysCs) {
    if (sourceTimes.length != delaysCs.length) {
      throw ArgumentError('Times and delays must have the same length.');
    }
  }

  /// Position in the source video for each output frame.
  final List<Duration> sourceTimes;

  /// Display time of each output frame in hundredths of a second.
  final List<int> delaysCs;
}

/// GIF delays for [count] frames at [fps] without accumulating rounding error.
///
/// The sum of the first n delays is always `n * 100 / fps` rounded.
List<int> frameDelays(int count, int fps) {
  RangeError.checkNotNegative(count, 'count');
  RangeError.checkValueInInterval(fps, 1, maxFps, 'fps');
  int at(int n) => (n * 100 / fps).round();
  return [for (var i = 0; i < count; i++) at(i + 1) - at(i)];
}

/// Plans the frames for the part of a video between [start] and [end].
///
/// [speed] 2 plays twice as fast. The result is cut at [maxGifDuration].
/// With [reverse] the same pictures are listed last first. With [boomerang]
/// they then play back again, without repeating either end, and each way gets
/// half of [maxGifDuration].
FramePlan planFrames({
  required Duration start,
  required Duration end,
  required int fps,
  double speed = 1,
  bool reverse = false,
  bool boomerang = false,
}) {
  if (start.isNegative || end <= start) {
    throw ArgumentError('The range $start to $end is empty or negative.');
  }
  if (!speed.isFinite || speed < 0.1 || speed > 10) {
    throw ArgumentError.value(speed, 'speed', 'Use 0.1 to 10');
  }
  RangeError.checkValueInInterval(fps, 1, maxFps, 'fps');
  var length = (end - start).inMicroseconds / speed;
  final longest = maxGifDuration.inMicroseconds / (boomerang ? 2 : 1);
  if (length > longest) length = longest;
  // The tolerance keeps an exact multiple from gaining a frame.
  var count = (length * fps / 1e6 - 1e-6).ceil();
  if (count < 1) count = 1;
  final times = [
    for (var i = 0; i < count; i++)
      start + Duration(microseconds: (i * 1e6 * speed / fps).round()),
  ];
  var order = reverse ? times.reversed.toList() : times;
  if (boomerang) order = bounce(order);
  return FramePlan(order, frameDelays(order.length, fps));
}

/// [frames] followed by the way back, leaving out the first and last.
List<T> bounce<T>(List<T> frames) => [
      ...frames,
      for (var i = frames.length - 2; i > 0; i--) frames[i],
    ];
