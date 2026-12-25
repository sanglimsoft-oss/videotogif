import 'package:test/test.dart';
import 'package:videotogif_core/videotogif_core.dart';

void main() {
  test('plays forward and back without repeating an end', () {
    expect(bounce([1, 2, 3, 4]), [1, 2, 3, 4, 3, 2]);
    expect(bounce([1, 2]), [1, 2]);
    expect(bounce([1]), [1]);
  });

  test('plans the way back and keeps within the longest GIF', () {
    final plan = planFrames(
      start: Duration.zero,
      end: const Duration(seconds: 30),
      fps: 10,
      boomerang: true,
    );
    expect(plan.sourceTimes.length, 148);
    expect(plan.sourceTimes.last, const Duration(milliseconds: 100));
    expect(
      plan.delaysCs.reduce((a, b) => a + b),
      lessThanOrEqualTo(maxGifDuration.inMilliseconds ~/ 10),
    );
  });

  test('is kept in the saved settings and off when absent', () {
    final settings = GifSettings(
      end: const Duration(seconds: 1),
      boomerang: true,
    );
    final json = settings.toJson();
    expect(GifSettings.fromJson(json).boomerang, isTrue);
    json.remove('boomerang');
    expect(GifSettings.fromJson(json).boomerang, isFalse);
  });
}
