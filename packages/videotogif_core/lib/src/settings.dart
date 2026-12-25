import 'geometry.dart';
import 'timing.dart';

/// How colors are chosen.
enum PaletteMode {
  /// One palette for the whole animation.
  shared,

  /// A new palette for every frame.
  perFrame,
}

/// The choices a user makes for one conversion.
class GifSettings {
  /// Creates settings; throws [ArgumentError] on values out of range.
  GifSettings({
    this.start = Duration.zero,
    required this.end,
    this.fps = 10,
    this.speed = 1,
    this.reverse = false,
    this.maxWidth = 480,
    this.crop,
    this.paletteMode = PaletteMode.shared,
    this.dither = true,
    this.loop = true,
    this.boomerang = false,
  }) {
    if (start.isNegative || end <= start) {
      throw ArgumentError('The range $start to $end is empty or negative.');
    }
    RangeError.checkValueInInterval(fps, 1, maxFps, 'fps');
    if (!speed.isFinite || speed < 0.1 || speed > 10) {
      throw ArgumentError.value(speed, 'speed', 'Use 0.1 to 10');
    }
    RangeError.checkValueInInterval(maxWidth, 1, 0xffff, 'maxWidth');
  }

  /// Reads the output of [toJson]. Unknown keys are ignored.
  factory GifSettings.fromJson(Map<String, Object?> json) {
    if (json['version'] != 1) {
      throw const FormatException('Unsupported settings version.');
    }
    T read<T>(Map<Object?, Object?> map, String key) {
      final value = map[key];
      if (value is T) return value;
      throw FormatException('Missing or invalid "$key".');
    }

    try {
      final crop = json['crop'];
      if (crop != null && crop is! Map) {
        throw const FormatException('Missing or invalid "crop".');
      }
      return GifSettings(
        start: Duration(milliseconds: read<int>(json, 'startMs')),
        end: Duration(milliseconds: read<int>(json, 'endMs')),
        fps: read<int>(json, 'fps'),
        speed: read<num>(json, 'speed').toDouble(),
        reverse: read<bool>(json, 'reverse'),
        maxWidth: read<int>(json, 'maxWidth'),
        crop: crop is Map
            ? CropRect(read<int>(crop, 'left'), read<int>(crop, 'top'),
                read<int>(crop, 'width'), read<int>(crop, 'height'))
            : null,
        paletteMode: PaletteMode.values.asNameMap()[json['palette']] ??
            (throw const FormatException('Unknown palette mode.')),
        dither: read<bool>(json, 'dither'),
        loop: read<bool>(json, 'loop'),
        // Absent in settings saved before the choice existed.
        boomerang: json['boomerang'] == true,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid settings: $error');
    }
  }

  /// First moment of the source that is used.
  final Duration start;

  /// End of the used part.
  final Duration end;

  /// Output frames per second.
  final int fps;

  /// Playback speed factor.
  final double speed;

  /// Whether the animation runs backwards.
  final bool reverse;

  /// Widest output; smaller sources are not enlarged.
  final int maxWidth;

  /// Area of the source to keep, or null for all of it.
  final CropRect? crop;

  /// Shared or per-frame colors.
  final PaletteMode paletteMode;

  /// Whether error diffusion is applied.
  final bool dither;

  /// Whether the animation repeats forever.
  final bool loop;

  /// Whether it plays forward and then back.
  final bool boomerang;

  /// The frames these settings ask for.
  FramePlan plan() => planFrames(
      start: start,
      end: end,
      fps: fps,
      speed: speed,
      reverse: reverse,
      boomerang: boomerang);

  /// Returns a copy; [removeCrop] drops the crop area.
  GifSettings copyWith({
    Duration? start,
    Duration? end,
    int? fps,
    double? speed,
    bool? reverse,
    int? maxWidth,
    CropRect? crop,
    bool removeCrop = false,
    PaletteMode? paletteMode,
    bool? dither,
    bool? loop,
    bool? boomerang,
  }) =>
      GifSettings(
        start: start ?? this.start,
        end: end ?? this.end,
        fps: fps ?? this.fps,
        speed: speed ?? this.speed,
        reverse: reverse ?? this.reverse,
        maxWidth: maxWidth ?? this.maxWidth,
        crop: removeCrop ? null : crop ?? this.crop,
        paletteMode: paletteMode ?? this.paletteMode,
        dither: dither ?? this.dither,
        loop: loop ?? this.loop,
        boomerang: boomerang ?? this.boomerang,
      );

  /// A JSON map with millisecond precision.
  Map<String, Object?> toJson() => {
        'version': 1,
        'startMs': start.inMilliseconds,
        'endMs': end.inMilliseconds,
        'fps': fps,
        'speed': speed,
        'reverse': reverse,
        'maxWidth': maxWidth,
        if (crop != null)
          'crop': {
            'left': crop!.left,
            'top': crop!.top,
            'width': crop!.width,
            'height': crop!.height,
          },
        'palette': paletteMode.name,
        'dither': dither,
        'loop': loop,
        'boomerang': boomerang,
      };
}
