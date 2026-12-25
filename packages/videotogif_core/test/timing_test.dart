import 'package:test/test.dart';
import 'package:videotogif_core/videotogif_core.dart';

Duration ms(int value) => Duration(milliseconds: value);

void main() {
  test('spreads rounding over the delays', () {
    expect(frameDelays(6, 30), [3, 4, 3, 3, 4, 3]);
    expect(frameDelays(450, 30).reduce((a, b) => a + b), 1500);
    expect(frameDelays(0, 10), isEmpty);
    expect(() => frameDelays(1, 51), throwsRangeError);
  });

  test('samples the range at the requested speed', () {
    final plan = planFrames(start: ms(1000), end: ms(2000), fps: 4, speed: 2);
    expect(plan.sourceTimes, [ms(1000), ms(1500)]);
    expect(plan.delaysCs, [25, 25]);
  });

  test('reverses the source order', () {
    final plan = planFrames(start: ms(0), end: ms(300), fps: 10, reverse: true);
    expect(plan.sourceTimes, [ms(200), ms(100), ms(0)]);
  });

  test('cuts the output at 15 seconds', () {
    final plan = planFrames(start: ms(0), end: ms(60000), fps: 10);
    expect(plan.sourceTimes, hasLength(150));
    expect(plan.sourceTimes.last, ms(14900));
  });

  test('always gives one frame and rejects bad input', () {
    expect(planFrames(start: ms(0), end: ms(1), fps: 1).sourceTimes, [ms(0)]);
    expect(() => planFrames(start: ms(5), end: ms(5), fps: 10),
        throwsArgumentError);
    expect(() => planFrames(start: ms(0), end: ms(5), fps: 10, speed: 0),
        throwsArgumentError);
    expect(
        () => planFrames(start: ms(0), end: ms(5), fps: 0), throwsRangeError);
    expect(() => FramePlan([ms(0)], []), throwsArgumentError);
  });
}
