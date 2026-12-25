import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:videotogif_core/videotogif_core.dart';

import 'captions.dart';
import 'encode_worker.dart';
import 'frame_source.dart';

/// Everything needed to make one GIF.
class GifJob {
  GifJob({
    required this.source,
    required this.settings,
    this.photoSeconds = 0.5,
    this.captions = const [],
  });

  final FrameSource source;

  /// Range, fps and reverse apply to videos only.
  final GifSettings settings;

  /// How long each photo stays at speed 1.
  final double photoSeconds;
  final List<Caption> captions;

  bool get fromPhotos => source is PhotoSource;

  CropRect get crop =>
      settings.crop ?? CropRect(0, 0, source.width, source.height);

  PixelSize get size => outputSize(crop.width, crop.height, settings.maxWidth);

  /// Video position and photo index of each output frame, with its delay.
  List<({Duration position, int index, int delayCs})> get frames {
    final photos = source;
    if (photos is PhotoSource) {
      final delay = max(2, (photoSeconds * 100 / settings.speed).round());
      final order = [for (var i = 0; i < photos.photos.length; i++) i];
      final played = settings.reverse ? order.reversed.toList() : order;
      return [
        for (final i in settings.boomerang ? bounce(played) : played)
          (position: Duration.zero, index: i, delayCs: delay),
      ];
    }
    final plan = settings.plan();
    return [
      for (var i = 0; i < plan.sourceTimes.length; i++)
        (position: plan.sourceTimes[i], index: 0, delayCs: plan.delaysCs[i]),
    ];
  }

  Duration get outputDuration =>
      Duration(milliseconds: frames.fold(0, (sum, f) => sum + f.delayCs * 10));
}

/// Indices of at most [count] items spread evenly over [length].
List<int> spread(int length, int count) {
  if (length <= count) return [for (var i = 0; i < length; i++) i];
  return [for (var i = 0; i < count; i++) (i * length / count).floor()];
}

/// Thrown when the user stops a running job.
class JobCancelled implements Exception {}

/// Turns a [GifJob] into a file.
class GifMaker {
  const GifMaker();

  Future<Uint8List> _read(
    GifJob job,
    ({Duration position, int index, int delayCs}) frame,
  ) => job.source.read(
    position: frame.position,
    index: frame.index,
    crop: job.crop,
    size: job.size,
  );

  Future<List<Uint8List>> _samples(GifJob job, int count) async {
    final frames = job.frames;
    return [
      for (final i in spread(frames.length, count)) await _read(job, frames[i]),
    ];
  }

  /// Approximate file size in bytes.
  Future<int> estimate(GifJob job) async {
    final samples = await _samples(job, 3);
    final layer = await renderCaptionLayer(job.captions, job.size);
    return _estimate(
      samples,
      layer,
      job.size,
      job.frames.length,
      job.settings.dither,
    );
  }

  // Static so that the isolate closure does not capture the job.
  static Future<int> _estimate(
    List<Uint8List> samples,
    Uint8List? layer,
    PixelSize size,
    int count,
    bool dither,
  ) => Isolate.run(() {
    final builder = PaletteBuilder();
    final frames = <GifFrame>[];
    for (final rgba in samples) {
      if (layer != null) composite(rgba, layer);
      builder.add(rgba);
      frames.add(GifFrame(rgba: rgba, width: size.width, height: size.height));
    }
    return estimateGifBytes(
      frames,
      count,
      palette: builder.build(),
      dither: dither,
    );
  });

  static Future<GifPalette> _palette(
    List<Uint8List> samples,
    Uint8List? layer,
  ) => Isolate.run(() {
    final builder = PaletteBuilder();
    for (final rgba in samples) {
      if (layer != null) composite(rgba, layer);
      builder.add(rgba);
    }
    return builder.build();
  });

  /// Writes the GIF to [path]. Returns its size in bytes.
  ///
  /// [retry] is awaited once when reading a frame fails, for example because
  /// the app was in the background; the frame is then read again.
  Future<int> make(
    GifJob job,
    String path, {
    required void Function(double progress) onProgress,
    required bool Function() cancelled,
    Future<void> Function()? retry,
  }) async {
    void check() {
      if (cancelled()) throw JobCancelled();
    }

    final layer = await renderCaptionLayer(job.captions, job.size);
    final palette = job.settings.paletteMode == PaletteMode.shared
        ? await _palette(await _samples(job, 10), layer)
        : null;
    check();
    final worker = await EncodeWorker.start(
      path: path,
      size: job.size,
      palette: palette,
      dither: job.settings.dither,
      loop: job.settings.loop,
      layer: layer,
    );
    var done = false;
    try {
      final frames = job.frames;
      for (var i = 0; i < frames.length; i++) {
        check();
        Uint8List rgba;
        try {
          rgba = await _read(job, frames[i]);
        } catch (_) {
          if (retry == null) rethrow;
          await retry();
          rgba = await _read(job, frames[i]);
        }
        await worker.add(rgba, frames[i].delayCs);
        onProgress((i + 1) / frames.length);
      }
      final bytes = await worker.finish();
      done = true;
      return bytes;
    } finally {
      worker.dispose();
      if (!done) {
        final file = File(path);
        if (file.existsSync()) file.deleteSync();
      }
    }
  }
}
