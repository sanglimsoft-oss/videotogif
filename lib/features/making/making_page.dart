import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../core/tr.dart';
import '../../data/gif_library.dart';
import '../../data/services.dart';
import '../../media/gif_job.dart';
import '../result/result_page.dart';

/// Whether an error means the device has no room left.
bool isStorageFull(Object error) =>
    error is FileSystemException && error.osError?.errorCode == 28;

/// Step 4: progress while the GIF is made.
class MakingPage extends ConsumerStatefulWidget {
  const MakingPage({super.key, required this.job});

  final GifJob job;

  @override
  ConsumerState<MakingPage> createState() => _MakingPageState();
}

class _MakingPageState extends ConsumerState<MakingPage> {
  double _progress = 0;
  Object? _error;
  bool _cancelled = false;
  AppLifecycleListener? _lifecycle;
  Completer<void>? _resumed;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _resume);
    _run();
  }

  void _resume() {
    final waiting = _resumed;
    if (waiting != null && !waiting.isCompleted) waiting.complete();
  }

  @override
  void dispose() {
    _cancelled = true;
    _resume();
    _lifecycle?.dispose();
    super.dispose();
  }

  /// Waits until the app is in front again before a frame is read once more.
  Future<void> _waitForForeground() async {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) return;
    final waiting = _resumed = Completer<void>();
    await waiting.future;
    _resumed = null;
  }

  Future<void> _run() async {
    setState(() {
      _progress = 0;
      _error = null;
    });
    String? path;
    try {
      final library = await ref.read(libraryProvider.future);
      path = library.newPath();
      final job = widget.job;
      final bytes = await ref
          .read(makerProvider)
          .make(
            job,
            path,
            onProgress: (p) {
              if (mounted) setState(() => _progress = p);
            },
            cancelled: () => _cancelled,
            retry: _waitForForeground,
          );
      final record = GifRecord(
        name: path.split('/').last,
        created: DateTime.now(),
        width: job.size.width,
        height: job.size.height,
        bytes: bytes,
      );
      if (!mounted || _cancelled) {
        // Cancelled just as it finished.
        File(path).deleteSync();
        return;
      }
      await ref.read(recentProvider.notifier).add(record);
      if (!mounted || _cancelled) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => ResultPage(record: record)),
      );
    } on JobCancelled {
      // The page is already closing.
    } catch (error) {
      // A file that did not reach the list would only take up space.
      if (path != null && File(path).existsSync()) File(path).deleteSync();
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    // The page stays mounted while it animates away, so leaving it has to
    // cancel at once or a finishing job would replace the page underneath.
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        _cancelled = true;
        _resume();
      },
      child: _page(context, error),
    );
  }

  Widget _page(BuildContext context, Object? error) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Making GIF', '만드는 중'))),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(SlGap.l),
            child: Column(
              children: error == null
                  ? [
                      RingGauge(
                        progress: _progress,
                        size: 220,
                        child: HeroNumber('${(_progress * 100).floor()}%'),
                      ),
                      const SizedBox(height: SlGap.m),
                      // Moves while the colors are picked, before frame one.
                      if (_progress == 0) ...[
                        const LinearProgressIndicator(),
                        const SizedBox(height: SlGap.s),
                      ],
                      Text(
                        tr(
                          context,
                          'Keep the app open for the fastest result.',
                          '앱을 켜 두면 가장 빨리 끝납니다.',
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: SlGap.l),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(tr(context, 'Cancel', '취소')),
                      ),
                    ]
                  : [
                      const Icon(Icons.error_outline, size: 48),
                      const SizedBox(height: SlGap.m),
                      Text(
                        isStorageFull(error)
                            ? tr(
                                context,
                                'Not enough storage space. Free some space '
                                    'and try again.',
                                '저장 공간이 부족합니다. 공간을 비운 뒤 다시 '
                                    '시도해 주세요.',
                              )
                            : tr(
                                context,
                                'The GIF could not be made. Try a smaller '
                                    'size or another file.',
                                'GIF를 만들지 못했습니다. 크기를 줄이거나 다른 '
                                    '파일로 시도해 주세요.',
                              ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: SlGap.l),
                      FilledButton(
                        onPressed: _run,
                        child: Text(tr(context, 'Try again', '다시 시도')),
                      ),
                    ],
            ),
          ),
        ),
      ),
    );
  }
}
