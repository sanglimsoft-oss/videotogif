import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:videotogif_core/videotogif_core.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../core/tr.dart';
import '../../media/frame_source.dart';
import 'crop_editor.dart';
import 'options_page.dart';

/// Keeps a range valid after a slider change: 0.2 s to 15 s long.
RangeValues limitRange(RangeValues old, RangeValues next, double duration) {
  final max = maxGifDuration.inMilliseconds.toDouble();
  final min = duration < 200 ? duration : 200.0;
  var start = next.start, end = next.end;
  final movedStart = start != old.start;
  if (end - start > max) {
    if (movedStart) {
      end = start + max;
    } else {
      start = end - max;
    }
  }
  if (end - start < min) {
    if (movedStart) {
      start = (end - min).clamp(0, duration);
      end = start + min;
    } else {
      end = (start + min).clamp(0, duration);
      start = end - min;
    }
  }
  return RangeValues(start, end);
}

/// Step 2: choose the part of the video and the area to keep.
class TrimCropPage extends StatefulWidget {
  const TrimCropPage({super.key, required this.source});

  final FrameSource source;

  @override
  State<TrimCropPage> createState() => _TrimCropPageState();
}

class _TrimCropPageState extends State<TrimCropPage> {
  late CropRect _crop = CropRect(
    0,
    0,
    widget.source.width,
    widget.source.height,
  );
  double? _ratio;
  VideoPlayerController? _player;
  RangeValues _range = const RangeValues(0, 1);
  double _duration = 1;

  @override
  void initState() {
    super.initState();
    final source = widget.source;
    if (source is VideoSource) {
      _duration = source.duration.inMilliseconds.toDouble().clamp(1, 1e12);
      _range = RangeValues(
        0,
        _duration.clamp(0, maxGifDuration.inMilliseconds.toDouble()),
      );
      _startPlayer(source.path);
    }
  }

  Future<void> _startPlayer(String path) async {
    final player = VideoPlayerController.file(File(path));
    try {
      await player.initialize();
      await player.setVolume(0);
      await player.play();
    } catch (_) {
      // The range can still be chosen without a preview.
      await player.dispose();
      return;
    }
    if (!mounted) {
      await player.dispose();
      return;
    }
    player.addListener(_loop);
    setState(() => _player = player);
  }

  void _loop() {
    final player = _player!;
    final at = player.value.position.inMilliseconds;
    final running = player.value.isPlaying && at >= _range.end;
    if (running || player.value.isCompleted) {
      player.seekTo(Duration(milliseconds: _range.start.round()));
      player.play();
    }
  }

  @override
  void dispose() {
    _player?.removeListener(_loop);
    _player?.dispose();
    super.dispose();
  }

  void _setRatio(double? ratio) => setState(() {
    _ratio = ratio;
    final source = widget.source;
    _crop = ratio == null
        ? CropRect(0, 0, source.width, source.height)
        : centerCrop(source.width, source.height, ratio);
  });

  void _next() {
    _player?.pause();
    final source = widget.source;
    final video = source is VideoSource;
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => OptionsPage(
              source: source,
              crop: _crop,
              start: video
                  ? Duration(milliseconds: _range.start.round())
                  : Duration.zero,
              end: video
                  ? Duration(milliseconds: _range.end.round())
                  : const Duration(seconds: 1),
            ),
          ),
        )
        .then((_) {
          if (mounted) _player?.play();
        });
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    final video = source is VideoSource;
    final player = _player;
    final Widget picture = switch (source) {
      PhotoSource() => Image.memory(source.photos.first, fit: BoxFit.fill),
      _ when player != null => VideoPlayer(player),
      _ => ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
    };
    final ratios = <String, double?>{
      tr(context, 'Original', '원본'): null,
      '1:1': 1,
      '4:3': 4 / 3,
      '3:4': 3 / 4,
      '16:9': 16 / 9,
      '9:16': 9 / 16,
    };
    Duration ms(double v) => Duration(milliseconds: v.round());
    return Scaffold(
      appBar: AppBar(
        title: Text(
          video
              ? tr(context, 'Range and crop', '구간·자르기')
              : tr(context, 'Crop', '자르기'),
        ),
      ),
      bottomNavigationBar: ActionDock(
        action: ActionDot(
          icon: Icons.arrow_forward,
          tooltip: tr(context, 'Next', '다음'),
          onPressed: _next,
        ),
        title: tr(context, 'Next', '다음'),
        caption: '${_crop.width} × ${_crop.height} px',
        onTap: _next,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(SlGap.m),
                child: CropEditor(
                  sourceWidth: source.width,
                  sourceHeight: source.height,
                  crop: _crop,
                  ratio: _ratio,
                  onChanged: (c) => setState(() => _crop = c),
                  child: picture,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: SlGap.s),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: SlGap.s,
                children: [
                  for (final e in ratios.entries)
                    ChoiceChip(
                      label: Text(e.key),
                      labelPadding: const EdgeInsets.symmetric(
                        horizontal: SlGap.xs,
                      ),
                      selected: _ratio == e.value,
                      onSelected: (_) => _setRatio(e.value),
                    ),
                ],
              ),
            ),
            if (video) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: SlGap.m),
                child: Text(
                  '${formatSeconds(ms(_range.start))} – '
                  '${formatSeconds(ms(_range.end))} s '
                  '(${formatSeconds(ms(_range.end - _range.start))} s, '
                  '${tr(context, 'up to 15 s', '최대 15초')})',
                  textAlign: TextAlign.center,
                ),
              ),
              RangeSlider(
                max: _duration,
                values: _range,
                onChanged: (next) {
                  final limited = limitRange(_range, next, _duration);
                  final startMoved = limited.start != _range.start;
                  setState(() => _range = limited);
                  _player?.seekTo(ms(startMoved ? limited.start : limited.end));
                },
                onChangeEnd: (_) {
                  _player?.seekTo(ms(_range.start));
                  _player?.play();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
