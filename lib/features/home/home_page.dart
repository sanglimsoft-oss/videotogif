import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../core/app_info.dart';
import '../../core/tr.dart';
import '../../data/gif_library.dart';
import '../../data/services.dart';
import '../../media/frame_source.dart';
import '../editor/trim_crop_page.dart';
import '../result/result_page.dart';
import '../settings/settings_page.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  bool _opening = false;

  Future<void> _open(Future<Widget?> Function() next) async {
    if (_opening) return;
    setState(() => _opening = true);
    final messenger = ScaffoldMessenger.of(context);
    final failed = tr(
      context,
      'Could not open the selection. Try another file.',
      '선택한 파일을 열 수 없습니다. 다른 파일로 시도해 주세요.',
    );
    Widget? page;
    try {
      page = await next();
    } catch (_) {
      // Errors too, so that the buttons never stay disabled.
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
    if (!mounted) return;
    setState(() => _opening = false);
    if (page == null) return;
    final target = page;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => target));
  }

  Future<void> _video() => _open(() async {
    final source = await ref.read(deviceProvider).pickVideo();
    return source == null ? null : TrimCropPage(source: source);
  });

  Future<void> _photos() => _open(() async {
    final photos = await ref.read(deviceProvider).pickPhotos();
    if (photos.isEmpty) return null;
    return TrimCropPage(source: await PhotoSource.open(photos));
  });

  @override
  Widget build(BuildContext context) {
    final recent = ref.watch(recentProvider).value ?? const <GifRecord>[];
    final library = ref.watch(libraryProvider).value;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, AppInfo.nameEn, AppInfo.nameKo)),
        actions: [
          IconButton(
            tooltip: tr(context, 'Settings', '설정'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
      ),
      bottomNavigationBar: ActionDock(
        action: ActionDot(
          icon: Icons.movie_outlined,
          tooltip: tr(context, 'From video', '동영상에서'),
          onPressed: _opening ? null : _video,
        ),
        title: tr(context, 'From video', '동영상에서'),
        onTap: _opening ? null : _video,
        trailing: IconButton(
          tooltip: tr(context, 'From photos', '사진에서'),
          icon: const Icon(Icons.photo_library_outlined),
          onPressed: _opening ? null : _photos,
        ),
      ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(SlGap.m),
              sliver: SliverList.list(
                children: [
                  if (_opening) const LinearProgressIndicator(),
                  Text(
                    tr(context, 'Recent GIFs', '최근 GIF'),
                    style: theme.textTheme.titleMedium,
                  ),
                  if (recent.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: SlGap.s),
                      child: Text(
                        tr(
                          context,
                          'GIFs you make appear here.',
                          '만든 GIF가 여기에 모입니다.',
                        ),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                ],
              ),
            ),
            if (library != null)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: SlGap.m),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 180,
                    mainAxisSpacing: SlGap.s,
                    crossAxisSpacing: SlGap.s,
                  ),
                  itemCount: recent.length,
                  itemBuilder: (context, i) {
                    final record = recent[i];
                    return Semantics(
                      button: true,
                      label:
                          'GIF ${record.width}×${record.height}, '
                          '${formatBytes(record.bytes)}',
                      child: Card(
                        child: InkWell(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ResultPage(record: record),
                            ),
                          ),
                          child: Image.file(
                            library.file(record),
                            fit: BoxFit.cover,
                            cacheWidth: 360,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
