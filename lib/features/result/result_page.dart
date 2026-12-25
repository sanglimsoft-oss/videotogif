import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';

import '../../core/tr.dart';
import '../../data/gif_library.dart';
import '../../data/services.dart';

/// A finished GIF with save, share and delete.
class ResultPage extends ConsumerWidget {
  const ResultPage({super.key, required this.record});

  final GifRecord record;

  Future<void> _save(BuildContext context, WidgetRef ref, String path) async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = tr(context, 'Saved to your photos.', '사진 보관함에 저장했습니다.');
    final denied = tr(
      context,
      'Photo access is off. Allow it in the system settings.',
      '사진 저장 권한이 꺼져 있습니다. 시스템 설정에서 허용해 주세요.',
    );
    final full = tr(
      context,
      'Not enough storage space to save.',
      '저장 공간이 부족해 저장하지 못했습니다.',
    );
    final failed = tr(context, 'Could not save.', '저장하지 못했습니다.');
    String message;
    try {
      await ref.read(deviceProvider).saveToGallery(path);
      message = saved;
    } on GalException catch (error) {
      message = switch (error.type) {
        GalExceptionType.permissionDenied => denied,
        GalExceptionType.notEnoughSpace => full,
        _ => failed,
      };
    } catch (_) {
      message = failed;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _share(BuildContext context, WidgetRef ref, String path) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = tr(context, 'Could not share.', '공유하지 못했습니다.');
    final box = context.findRenderObject() as RenderBox?;
    try {
      await ref
          .read(deviceProvider)
          .share(
            path,
            box == null ? null : box.localToGlobal(Offset.zero) & box.size,
          );
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'Delete this GIF?', '이 GIF를 삭제할까요?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr(context, 'Cancel', '취소')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(tr(context, 'Delete', '삭제')),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final failed = tr(context, 'Could not delete.', '삭제하지 못했습니다.');
    try {
      await ref.read(recentProvider.notifier).remove(record);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
      return;
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider).value;
    final file = library?.file(record);
    return Scaffold(
      appBar: AppBar(
        title: const Text('GIF'),
        actions: [
          IconButton(
            tooltip: tr(context, 'Home', '처음으로'),
            icon: const Icon(Icons.home_outlined),
            onPressed: () =>
                Navigator.of(context).popUntil((route) => route.isFirst),
          ),
          IconButton(
            tooltip: tr(context, 'Delete', '삭제'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: file == null
                    ? const SizedBox.shrink()
                    : Image.file(
                        file,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.broken_image_outlined, size: 48),
                      ),
              ),
            ),
            Text(
              '${record.width}×${record.height} · ${formatBytes(record.bytes)}',
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: file == null
                          ? null
                          : () => _save(context, ref, file.path),
                      child: Text(tr(context, 'Save', '저장')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Builder(
                      builder: (context) => OutlinedButton(
                        onPressed: file == null
                            ? null
                            : () => _share(context, ref, file.path),
                        child: Text(tr(context, 'Share', '공유')),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
