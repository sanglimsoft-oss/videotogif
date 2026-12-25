import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../media/captions.dart';
import '../../media/gif_job.dart';

/// Plays a few small frames of a job with its speed, direction and captions.
class JobPreview extends StatefulWidget {
  const JobPreview({super.key, required this.job});

  final GifJob job;

  @override
  State<JobPreview> createState() => _JobPreviewState();
}

class _JobPreviewState extends State<JobPreview> {
  static const _count = 20;

  /// Frames keyed by photo index or video millisecond.
  final Map<int, ui.Image> _images = {};
  List<({int key, int delayCs})> _sequence = [];
  Timer? _timer;
  int _at = 0;
  int _generation = 0;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(JobPreview old) {
    super.didUpdateWidget(old);
    final a = old.job, b = widget.job;
    if (a.source != b.source ||
        a.settings.fps != b.settings.fps ||
        a.settings.speed != b.settings.speed ||
        a.settings.reverse != b.settings.reverse ||
        a.settings.boomerang != b.settings.boomerang ||
        a.photoSeconds != b.photoSeconds) {
      if (a.source != b.source) {
        // Keys are photo indices, which mean something else after a reorder.
        for (final image in _images.values) {
          image.dispose();
        }
        _images.clear();
      }
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    _failed = false;
    final job = widget.job;
    final frames = job.frames;
    final picked = spread(frames.length, _count);
    _sequence = [
      for (var n = 0; n < picked.length; n++)
        (
          key: job.fromPhotos
              ? frames[picked[n]].index
              : frames[picked[n]].position.inMilliseconds,
          // A skipped frame's time goes to the one shown before it.
          delayCs: frames
              .sublist(
                picked[n],
                n + 1 < picked.length ? picked[n + 1] : frames.length,
              )
              .fold(0, (sum, f) => sum + f.delayCs),
        ),
    ];
    _at = 0;
    // Frames of an earlier speed or frame rate would pile up otherwise.
    final wanted = {for (final f in _sequence) f.key};
    _images.removeWhere((key, image) {
      if (wanted.contains(key)) return false;
      image.dispose();
      return true;
    });
    final crop = job.crop;
    final scale = min(1.0, 320 / max(crop.width, crop.height));
    final size = (
      width: max(1, (crop.width * scale).round()),
      height: max(1, (crop.height * scale).round()),
    );
    try {
      for (var n = 0; n < picked.length; n++) {
        final key = _sequence[n].key;
        if (_images.containsKey(key)) continue;
        final frame = frames[picked[n]];
        final rgba = await job.source.read(
          position: frame.position,
          index: frame.index,
          crop: crop,
          size: size,
        );
        final done = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          rgba,
          size.width,
          size.height,
          ui.PixelFormat.rgba8888,
          done.complete,
        );
        final image = await done.future;
        if (!mounted || generation != _generation) {
          image.dispose();
          return;
        }
        setState(() => _images[key] = image);
        if (_timer == null) _tick();
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (mounted && generation == _generation && _timer == null) _tick();
  }

  void _tick() {
    if (_sequence.isEmpty) return;
    final current = _sequence[_at % _sequence.length];
    _timer = Timer(Duration(milliseconds: current.delayCs * 10), () {
      if (!mounted) return;
      setState(() => _at = (_at + 1) % _sequence.length);
      _tick();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _sequence.isEmpty
        ? null
        : _images[_sequence[_at % _sequence.length].key];
    final size = widget.job.size;
    return Center(
      child: AspectRatio(
        aspectRatio: size.width / size.height,
        child: image == null
            ? Center(
                child: _failed
                    ? const Icon(Icons.broken_image_outlined)
                    : const CircularProgressIndicator(),
              )
            : CustomPaint(
                size: Size.infinite,
                painter: _PreviewPainter(image, widget.job.captions),
              ),
      ),
    );
  }
}

class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.image, this.captions);

  final ui.Image image;
  final List<Caption> captions;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    paintCaptions(canvas, size, captions);
  }

  @override
  bool shouldRepaint(_PreviewPainter old) =>
      old.image != image || old.captions != captions;
}
