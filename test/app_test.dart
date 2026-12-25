import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:videotogif/data/gif_library.dart';
import 'package:videotogif/data/services.dart';
import 'package:videotogif/features/editor/crop_editor.dart';
import 'package:videotogif/features/editor/options_page.dart';
import 'package:videotogif/features/editor/trim_crop_page.dart';
import 'package:videotogif/features/home/home_page.dart';
import 'package:videotogif/media/frame_source.dart';
import 'package:videotogif/media/gif_job.dart';
import 'package:videotogif_core/videotogif_core.dart';

class _Source extends FrameSource {
  @override
  int get width => 640;
  @override
  int get height => 360;

  @override
  Future<Uint8List> read({
    Duration position = Duration.zero,
    int index = 0,
    required CropRect crop,
    required PixelSize size,
  }) async =>
      Uint8List(size.width * size.height * 4)
        ..fillRange(0, size.width * size.height * 4, 255);
}

class _Maker extends GifMaker {
  const _Maker();

  @override
  Future<int> estimate(GifJob job) async => 1234000;
}

Widget _app(Widget home, Locale locale, Directory folder) => ProviderScope(
  overrides: [
    makerProvider.overrideWithValue(const _Maker()),
    libraryProvider.overrideWith((ref) async => GifLibrary(folder)),
  ],
  child: MaterialApp(
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('ko')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
  ),
);

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('gif_test'));
  tearDown(() => folder.deleteSync(recursive: true));

  void smallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final locale in const [Locale('en'), Locale('ko')]) {
    testWidgets('home, crop and options fit 360x640 ($locale)', (tester) async {
      smallScreen(tester);
      await tester.pumpWidget(_app(const HomePage(), locale, folder));
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _app(TrimCropPage(source: _Source()), locale, folder),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _app(
          OptionsPage(
            source: _Source(),
            crop: CropRect(0, 0, 640, 360),
            start: Duration.zero,
            end: const Duration(seconds: 3),
          ),
          locale,
          folder,
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('1.2 MB'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('choosing a ratio changes the crop', (tester) async {
    smallScreen(tester);
    await tester.pumpWidget(
      _app(TrimCropPage(source: _Source()), const Locale('en'), folder),
    );
    await tester.tap(find.text('1:1'));
    await tester.pump();
    expect(find.text('360 × 360 px'), findsOneWidget);
  });

  test('dragging a corner keeps the crop inside the picture', () {
    final crop = dragCrop(
      CropRect(0, 0, 640, 360),
      640,
      360,
      left: true,
      right: false,
      top: true,
      bottom: false,
      dx: 100,
      dy: 50,
    );
    expect(crop, CropRect(100, 50, 540, 310));
  });

  test('a range never exceeds 15 seconds', () {
    final range = limitRange(
      const RangeValues(0, 15000),
      const RangeValues(0, 30000),
      60000,
    );
    expect(range.end - range.start, 15000);
    expect(range.end, 30000);
  });

  test('the library keeps the newest GIF first and deletes files', () {
    final library = GifLibrary(folder);
    for (final name in ['a.gif', 'b.gif']) {
      File('${folder.path}/$name').writeAsBytesSync([0]);
      library.add(
        GifRecord(
          name: name,
          created: DateTime(2026),
          width: 1,
          height: 1,
          bytes: 1,
        ),
      );
    }
    expect(library.load().map((r) => r.name), ['b.gif', 'a.gif']);
    library.remove(library.load().first);
    expect(library.load().single.name, 'a.gif');
    expect(File('${folder.path}/b.gif').existsSync(), isFalse);
  });
}
