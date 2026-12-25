import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../media/frame_source.dart';
import '../media/gif_job.dart';
import 'gif_library.dart';

/// System pickers and the gallery, replaceable in tests.
class Device {
  const Device();

  /// A video chosen by the user, or null if they cancel.
  Future<VideoSource?> pickVideo() async {
    final file = await ImagePicker().pickVideo(source: ImageSource.gallery);
    return file == null ? null : VideoSource.open(file.path);
  }

  /// Photos chosen by the user; empty if they cancel.
  Future<List<Uint8List>> pickPhotos() async {
    final files = await ImagePicker().pickMultiImage(
      maxWidth: 2048,
      maxHeight: 2048,
    );
    return [for (final file in files) await file.readAsBytes()];
  }

  Future<void> saveToGallery(String path) async {
    // Android 10 and older only write after the permission is asked for. A
    // refusal surfaces as a GalException from the write itself.
    if (!await Gal.hasPermission()) await Gal.requestPermission();
    await Gal.putImage(path);
  }

  Future<void> share(String path, Rect? origin) => SharePlus.instance.share(
    ShareParams(
      files: [XFile(path, mimeType: 'image/gif')],
      sharePositionOrigin: origin,
    ),
  );
}

final deviceProvider = Provider<Device>((ref) => const Device());

final makerProvider = Provider<GifMaker>((ref) => const GifMaker());

final libraryProvider = FutureProvider<GifLibrary>((ref) async {
  final documents = await getApplicationDocumentsDirectory();
  return GifLibrary(Directory('${documents.path}/gifs'));
});

class Recent extends AsyncNotifier<List<GifRecord>> {
  @override
  Future<List<GifRecord>> build() async =>
      (await ref.watch(libraryProvider.future)).load();

  Future<void> add(GifRecord record) async {
    final library = await ref.read(libraryProvider.future);
    library.add(record);
    state = AsyncData(library.load());
  }

  Future<void> remove(GifRecord record) async {
    final library = await ref.read(libraryProvider.future);
    library.remove(record);
    state = AsyncData(library.load());
  }
}

final recentProvider = AsyncNotifierProvider<Recent, List<GifRecord>>(
  Recent.new,
);
