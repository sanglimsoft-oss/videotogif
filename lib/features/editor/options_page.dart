import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:videotogif_core/videotogif_core.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../core/tr.dart';
import '../../data/services.dart';
import '../../media/captions.dart';
import '../../media/frame_source.dart';
import '../../media/gif_job.dart';
import '../making/making_page.dart';
import 'preview.dart';

/// Step 3: speed, size, frame rate and captions, with a preview.
class OptionsPage extends ConsumerStatefulWidget {
  const OptionsPage({
    super.key,
    required this.source,
    required this.crop,
    required this.start,
    required this.end,
  });

  final FrameSource source;
  final CropRect crop;
  final Duration start;
  final Duration end;

  @override
  ConsumerState<OptionsPage> createState() => _OptionsPageState();
}

class _OptionsPageState extends ConsumerState<OptionsPage> {
  late FrameSource _source = widget.source;
  late GifSettings _settings = GifSettings(
    start: widget.start,
    end: widget.end,
    crop: widget.crop,
  );
  double _photoSeconds = 0.5;
  List<Caption> _captions = const [Caption()];
  int? _estimate;
  bool _estimating = true;
  Timer? _debounce;
  int _request = 0;

  GifJob get _job => GifJob(
    source: _source,
    settings: _settings,
    photoSeconds: _photoSeconds,
    captions: _captions,
  );

  @override
  void initState() {
    super.initState();
    _refreshEstimate();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _change(VoidCallback change) {
    setState(() {
      change();
      _estimating = true;
    });
    _refreshEstimate();
  }

  void _refreshEstimate() {
    _debounce?.cancel();
    final request = ++_request;
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      int? bytes;
      try {
        bytes = await ref.read(makerProvider).estimate(_job);
      } catch (_) {
        bytes = null;
      }
      if (!mounted || request != _request) return;
      setState(() {
        _estimate = bytes;
        _estimating = false;
      });
    });
  }

  void _make() =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => MakingPage(job: _job)));

  /// Moves the photo at [i] one place earlier.
  Future<void> _movePhoto(int i) async {
    final source = _source as PhotoSource;
    final photos = [...source.photos];
    photos.insert(i - 1, photos.removeAt(i));
    // The canvas keeps the first photo's size so that the crop stays valid.
    final next = PhotoSource.sameCanvas(source, photos);
    _change(() => _source = next);
  }

  Widget _choices<T>(
    String label,
    Map<String, T> values,
    T selected,
    ValueChanged<T> onSelected,
  ) => Padding(
    padding: const EdgeInsets.only(top: SlGap.s),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: SlGap.s,
          children: [
            for (final e in values.entries)
              ChoiceChip(
                label: Text(e.key),
                selected: e.value == selected,
                onSelected: (_) => onSelected(e.value),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _caption(int i) {
    final caption = _captions[i];
    void update(Caption next) => _change(
      () => _captions = [
        for (var n = 0; n < _captions.length; n++) n == i ? next : _captions[n],
      ],
    );
    return Column(
      key: ValueKey('caption$i'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: SlGap.s),
        TextFormField(
          initialValue: caption.text,
          maxLength: 60,
          decoration: InputDecoration(
            labelText: '${tr(context, 'Text', '문구')} ${i + 1}',
          ),
          onChanged: (v) => update(_captions[i].copyWith(text: v)),
        ),
        Wrap(
          spacing: SlGap.s,
          runSpacing: SlGap.xs,
          children: [
            for (final (position, name) in [
              (CaptionPosition.top, tr(context, 'Top', '위')),
              (CaptionPosition.middle, tr(context, 'Middle', '가운데')),
              (CaptionPosition.bottom, tr(context, 'Bottom', '아래')),
            ])
              ChoiceChip(
                label: Text(name),
                selected: caption.position == position,
                onSelected: (_) => update(caption.copyWith(position: position)),
              ),
            for (final (scale, name) in [
              (0.06, tr(context, 'Small', '작게')),
              (0.09, tr(context, 'Medium', '보통')),
              (0.14, tr(context, 'Large', '크게')),
            ])
              ChoiceChip(
                label: Text(name),
                selected: caption.scale == scale,
                onSelected: (_) => update(caption.copyWith(scale: scale)),
              ),
            FilterChip(
              label: Text(tr(context, 'Black text', '검은 글자')),
              selected: caption.dark,
              onSelected: (v) => update(caption.copyWith(dark: v)),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    final size = job.size;
    final source = _source;
    final estimate = _estimate;
    // Slowing down can ask for more than a GIF is allowed to last. Playing
    // there and back leaves half of that for each way.
    final longest =
        maxGifDuration.inMilliseconds ~/ (_settings.boomerang ? 2 : 1);
    final cut =
        source is! PhotoSource &&
        (_settings.end - _settings.start).inMilliseconds / _settings.speed >
            longest;
    final used = Duration(milliseconds: (longest * _settings.speed).round());
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Options', '설정'))),
      bottomNavigationBar: ActionDock(
        action: ActionDot(
          icon: Icons.gif_box_outlined,
          tooltip: tr(context, 'Make GIF', 'GIF 만들기'),
          onPressed: _make,
        ),
        title: tr(context, 'Make GIF', 'GIF 만들기'),
        onTap: _make,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          // With the keyboard up on a short screen only the fields stay. The
          // children keep their places so that the text field keeps focus.
          builder: (context, box) => Column(
            children: [
              SizedBox(
                height: box.maxHeight < 320 ? 0 : box.maxHeight * 0.3,
                child: JobPreview(job: job),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    SlGap.m,
                    SlGap.s,
                    SlGap.m,
                    SlGap.m,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      HeroNumber(
                        _estimating
                            ? '…'
                            : estimate == null
                            ? '–'
                            : formatBytes(estimate).split(' ').first,
                        unit: _estimating || estimate == null
                            ? null
                            : formatBytes(estimate).split(' ').last,
                        caption:
                            '${_estimating
                                ? tr(context, 'estimating…', '크기 계산 중…')
                                : estimate == null
                                ? tr(context, 'size unknown', '크기 알 수 없음')
                                : tr(context, 'about', '약 크기')}'
                            ' · ${size.width}×${size.height} · '
                            '${job.frames.length} '
                            '${tr(context, 'frames', '프레임')} · '
                            '${formatSeconds(job.outputDuration)} s',
                      ),
                      _choices(
                        tr(context, 'Speed', '속도'),
                        const {
                          '0.5×': 0.5,
                          '1×': 1.0,
                          '1.5×': 1.5,
                          '2×': 2.0,
                          '3×': 3.0,
                        },
                        _settings.speed,
                        (v) => _change(
                          () => _settings = _settings.copyWith(speed: v),
                        ),
                      ),
                      _choices(
                        tr(context, 'Width (px)', '가로 크기 (px)'),
                        const {'240': 240, '360': 360, '480': 480, '720': 720},
                        _settings.maxWidth,
                        (v) => _change(
                          () => _settings = _settings.copyWith(maxWidth: v),
                        ),
                      ),
                      if (cut)
                        Text(
                          tr(
                            context,
                            'A GIF lasts up to 15 s: only the first '
                                '${formatSeconds(used)} s of the range are '
                                'used.',
                            'GIF는 최대 15초라서 구간의 앞 '
                                '${formatSeconds(used)}초만 사용합니다.',
                          ),
                        ),
                      if (source is PhotoSource) ...[
                        _choices(
                          tr(context, 'Time per photo', '사진당 시간'),
                          const {
                            '0.1 s': 0.1,
                            '0.25 s': 0.25,
                            '0.5 s': 0.5,
                            '1 s': 1.0,
                            '2 s': 2.0,
                          },
                          _photoSeconds,
                          (v) => _change(() => _photoSeconds = v),
                        ),
                        const SizedBox(height: SlGap.s),
                        Text(
                          tr(
                            context,
                            'Order (tap to move earlier)',
                            '순서 (누르면 앞으로)',
                          ),
                        ),
                        SizedBox(
                          height: 64,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: source.photos.length,
                            itemBuilder: (context, i) => Padding(
                              padding: const EdgeInsets.all(SlGap.xs),
                              child: InkWell(
                                onTap: i == 0 ? null : () => _movePhoto(i),
                                child: Image.memory(
                                  source.photos[i],
                                  width: 56,
                                  fit: BoxFit.cover,
                                  cacheWidth: 112,
                                  semanticLabel:
                                      '${tr(context, 'Photo', '사진')} ${i + 1}',
                                ),
                              ),
                            ),
                          ),
                        ),
                      ] else
                        _choices(
                          tr(context, 'Frames per second', '초당 프레임'),
                          const {'5': 5, '10': 10, '15': 15, '20': 20},
                          _settings.fps,
                          (v) => _change(
                            () => _settings = _settings.copyWith(fps: v),
                          ),
                        ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr(context, 'Reverse', '역재생')),
                        value: _settings.reverse,
                        onChanged: (v) => _change(
                          () => _settings = _settings.copyWith(reverse: v),
                        ),
                      ),
                      SwitchListTile(
                        key: const Key('boomerang'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr(context, 'Boomerang', '부메랑')),
                        subtitle: Text(
                          tr(context, 'Forward, then back', '앞으로 갔다가 되감기'),
                        ),
                        value: _settings.boomerang,
                        onChanged: (v) => _change(
                          () => _settings = _settings.copyWith(boomerang: v),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr(context, 'Repeat forever', '계속 반복')),
                        value: _settings.loop,
                        onChanged: (v) => _change(
                          () => _settings = _settings.copyWith(loop: v),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr(context, 'Smooth colors', '부드러운 색')),
                        subtitle: Text(
                          tr(
                            context,
                            'Dithering; files get larger',
                            '디더링 · 파일이 커집니다',
                          ),
                        ),
                        value: _settings.dither,
                        onChanged: (v) => _change(
                          () => _settings = _settings.copyWith(dither: v),
                        ),
                      ),
                      for (var i = 0; i < _captions.length; i++) _caption(i),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _captions.length < 2
                            ? TextButton.icon(
                                onPressed: () => _change(
                                  () => _captions = [
                                    ..._captions,
                                    const Caption(
                                      position: CaptionPosition.top,
                                    ),
                                  ],
                                ),
                                icon: const Icon(Icons.add),
                                label: Text(tr(context, 'Add text', '문구 추가')),
                              )
                            : TextButton.icon(
                                onPressed: () => _change(
                                  () => _captions = [_captions.first],
                                ),
                                icon: const Icon(Icons.remove),
                                label: Text(
                                  tr(context, 'Remove text 2', '문구 2 삭제'),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
