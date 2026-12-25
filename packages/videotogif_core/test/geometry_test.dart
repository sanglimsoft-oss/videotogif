import 'package:test/test.dart';
import 'package:videotogif_core/videotogif_core.dart';

void main() {
  test('centers the largest area of a ratio', () {
    expect(centerCrop(1920, 1080, 1), CropRect(420, 0, 1080, 1080));
    expect(centerCrop(1080, 1920, 16 / 9), CropRect(0, 656, 1080, 608));
  });

  test('moves and shrinks an area into the source', () {
    expect(
        fitCrop(CropRect(-5, 90, 50, 30), 100, 100), CropRect(0, 70, 50, 30));
    expect(fitCrop(CropRect(10, 10, 300, 10), 100, 50, ratio: 1),
        CropRect(10, 0, 50, 50));
  });

  test('limits the output width without enlarging', () {
    expect(outputSize(1920, 1080, 480), (width: 480, height: 270));
    expect(outputSize(320, 240, 480), (width: 320, height: 240));
    expect(outputSize(10000, 1, 10), (width: 10, height: 1));
  });

  test('rejects empty sizes and bad ratios', () {
    expect(() => CropRect(0, 0, 0, 1), throwsArgumentError);
    expect(() => outputSize(0, 1, 1), throwsArgumentError);
    expect(() => centerCrop(10, 10, 0), throwsArgumentError);
    expect(CropRect(1, 2, 3, 4).copyWith(top: 0), CropRect(1, 0, 3, 4));
    expect(CropRect(1, 2, 3, 4).hashCode, CropRect(1, 2, 3, 4).hashCode);
  });
}
