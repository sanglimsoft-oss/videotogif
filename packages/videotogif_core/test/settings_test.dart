import 'dart:convert';

import 'package:test/test.dart';
import 'package:videotogif_core/videotogif_core.dart';

void main() {
  final settings = GifSettings(
    end: const Duration(seconds: 3),
    speed: 1.5,
    crop: CropRect(1, 2, 3, 4),
    paletteMode: PaletteMode.perFrame,
  );

  Map<String, Object?> json() =>
      jsonDecode(jsonEncode(settings.toJson())) as Map<String, Object?>;

  test('survives JSON and ignores unknown keys', () {
    final read = GifSettings.fromJson(json()..['later'] = true);
    expect(read.toJson(), settings.toJson());
    expect(read.crop, settings.crop);
  });

  test('copyWith changes and removes fields', () {
    final copy = settings.copyWith(fps: 20, removeCrop: true);
    expect((copy.fps, copy.crop, copy.speed), (20, null, 1.5));
    expect(copy.toJson().containsKey('crop'), isFalse);
  });

  test('plans its own frames', () {
    // 3 s at 1.5x is 2 s of output at 10 fps.
    expect(settings.plan().sourceTimes, hasLength(20));
  });

  test('rejects broken data', () {
    for (final entry in <String, Object?>{
      'version': 2,
      'fps': 0,
      'speed': 'fast',
      'endMs': 0,
      'crop': 5,
      'palette': 'none',
      'loop': null,
    }.entries) {
      expect(
        () => GifSettings.fromJson(json()..[entry.key] = entry.value),
        throwsFormatException,
        reason: entry.key,
      );
    }
    expect(() => settings.copyWith(maxWidth: 0), throwsRangeError);
  });
}
