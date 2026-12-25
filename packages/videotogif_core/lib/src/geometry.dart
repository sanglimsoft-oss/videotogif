/// A crop area in source pixels.
class CropRect {
  /// Creates an area; it must not be empty.
  CropRect(this.left, this.top, this.width, this.height) {
    if (width < 1 || height < 1) {
      throw ArgumentError('A crop area needs a positive size.');
    }
  }

  /// Distance from the left edge.
  final int left;

  /// Distance from the top edge.
  final int top;

  /// Width in pixels.
  final int width;

  /// Height in pixels.
  final int height;

  /// Returns a copy with the given fields replaced.
  CropRect copyWith({int? left, int? top, int? width, int? height}) => CropRect(
        left ?? this.left,
        top ?? this.top,
        width ?? this.width,
        height ?? this.height,
      );

  @override
  bool operator ==(Object other) =>
      other is CropRect &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(left, top, width, height);

  @override
  String toString() => 'CropRect($left, $top, $width, $height)';
}

/// Width and height in pixels.
typedef PixelSize = ({int width, int height});

void _checkSize(int width, int height) {
  if (width < 1 || height < 1) {
    throw ArgumentError('Size ${width}x$height must be positive.');
  }
}

/// Makes [crop] fit inside the source, optionally at a fixed [ratio]
/// (width divided by height).
///
/// The size is reduced first, then the area is moved inside the edges.
CropRect fitCrop(CropRect crop, int sourceWidth, int sourceHeight,
    {double? ratio}) {
  _checkSize(sourceWidth, sourceHeight);
  var width = crop.width.toDouble();
  var height = crop.height.toDouble();
  if (ratio != null) {
    if (!ratio.isFinite || ratio <= 0) {
      throw ArgumentError.value(ratio, 'ratio', 'Must be positive');
    }
    height = width / ratio;
    var scale = 1.0;
    if (width > sourceWidth) scale = sourceWidth / width;
    if (height * scale > sourceHeight) scale = sourceHeight / height;
    width *= scale;
    height *= scale;
  }
  final w = width.round().clamp(1, sourceWidth);
  final h = height.round().clamp(1, sourceHeight);
  return CropRect(
    crop.left.clamp(0, sourceWidth - w),
    crop.top.clamp(0, sourceHeight - h),
    w,
    h,
  );
}

/// The largest centered area of the source with the given [ratio].
CropRect centerCrop(int sourceWidth, int sourceHeight, double ratio) {
  final fitted = fitCrop(
      CropRect(0, 0, sourceWidth, sourceHeight), sourceWidth, sourceHeight,
      ratio: ratio);
  return fitted.copyWith(
    left: (sourceWidth - fitted.width) ~/ 2,
    top: (sourceHeight - fitted.height) ~/ 2,
  );
}

/// Output size for a picture limited to [maxWidth], never enlarged.
PixelSize outputSize(int width, int height, int maxWidth) {
  _checkSize(width, height);
  _checkSize(maxWidth, 1);
  if (width <= maxWidth) return (width: width, height: height);
  final scaled = (height * maxWidth / width).round();
  return (width: maxWidth, height: scaled < 1 ? 1 : scaled);
}
