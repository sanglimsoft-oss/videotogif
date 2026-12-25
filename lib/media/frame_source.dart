import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:videotogif_core/videotogif_core.dart';

/// Pictures a GIF is made from. Sizes and crop areas are in upright pixels.
abstract class FrameSource {
  int get width;
  int get height;

  /// RGBA pixels of [crop], scaled to exactly [size].
  ///
  /// [position] selects a moment of a video; [index] selects a photo.
  Future<Uint8List> read({
    Duration position = Duration.zero,
    int index = 0,
    required CropRect crop,
    required PixelSize size,
  });
}

/// A video file, decoded by the platform.
class VideoSource extends FrameSource {
  VideoSource._(this.path, this.width, this.height, this.duration);

  static const channel = MethodChannel('app.videotogif/frames');

  static Future<VideoSource> open(String path) async {
    final info = await channel.invokeMapMethod<String, int>('probe', {
      'path': path,
    });
    if (info == null) throw const FormatException('Unreadable video.');
    return VideoSource._(
      path,
      info['width']!,
      info['height']!,
      Duration(milliseconds: info['durationMs']!),
    );
  }

  final String path;
  @override
  final int width;
  @override
  final int height;
  final Duration duration;

  @override
  Future<Uint8List> read({
    Duration position = Duration.zero,
    int index = 0,
    required CropRect crop,
    required PixelSize size,
  }) async {
    final last = max(0, duration.inMilliseconds - 40);
    final bytes = await channel.invokeMethod<Uint8List>('frame', {
      'path': path,
      'timeMs': position.inMilliseconds.clamp(0, last),
      'left': crop.left,
      'top': crop.top,
      'width': crop.width,
      'height': crop.height,
      'outWidth': size.width,
      'outHeight': size.height,
    });
    if (bytes == null || bytes.length != size.width * size.height * 4) {
      throw const FormatException('Unreadable video frame.');
    }
    return bytes;
  }
}

/// Still photos. The first one sets the canvas; the others are center-cropped
/// to the same shape.
class PhotoSource extends FrameSource {
  PhotoSource._(this.photos, this.width, this.height);

  /// Longest side of the canvas.
  static const maxSide = 2048;

  static Future<PhotoSource> open(List<Uint8List> photos) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(photos.first);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    // The codec applies the photo orientation, so measure the decoded image.
    final scale = min(1.0, maxSide / max(descriptor.width, descriptor.height));
    final codec = await descriptor.instantiateCodec(
      targetWidth: max(1, (descriptor.width * scale).round()),
    );
    final image = (await codec.getNextFrame()).image;
    final source = PhotoSource._(photos, image.width, image.height);
    image.dispose();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
    return source;
  }

  final List<Uint8List> photos;
  @override
  final int width;
  @override
  final int height;

  /// The same canvas with the photos in a new order.
  factory PhotoSource.sameCanvas(PhotoSource old, List<Uint8List> photos) =>
      PhotoSource._(photos, old.width, old.height);

  @override
  Future<Uint8List> read({
    Duration position = Duration.zero,
    int index = 0,
    required CropRect crop,
    required PixelSize size,
  }) async {
    final codec = await ui.instantiateImageCodec(photos[index]);
    final image = (await codec.getNextFrame()).image;
    // Part of this photo that covers the canvas.
    final cover = min(image.width / width, image.height / height);
    final dx = (image.width - width * cover) / 2;
    final dy = (image.height - height * cover) / 2;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final out = ui.Rect.fromLTWH(
      0,
      0,
      size.width.toDouble(),
      size.height.toDouble(),
    );
    canvas.drawRect(out, ui.Paint()..color = const ui.Color(0xffffffff));
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(
        dx + crop.left * cover,
        dy + crop.top * cover,
        crop.width * cover,
        crop.height * cover,
      ),
      out,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    final result = await picture.toImage(size.width, size.height);
    final data = await result.toByteData();
    result.dispose();
    picture.dispose();
    image.dispose();
    codec.dispose();
    return data!.buffer.asUint8List();
  }
}
