// Walks through the main screens with drawn pictures. To save them for the README:
// SHOTS=1 flutter test test/readme
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:videotogif/app.dart';
import 'package:videotogif/data/gif_library.dart';
import 'package:videotogif/data/services.dart';

import 'shot.dart';

/// A small landscape; [time] moves the sun from morning to evening.
Future<Uint8List> _scene(double time) async {
  const width = 960.0, height = 720.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final paint = Paint();
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, width, height),
    paint
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, height), [
        Color.lerp(const Color(0xff2f6fb0), const Color(0xff4b2e6f), time)!,
        Color.lerp(const Color(0xffbfe0f2), const Color(0xffffb36b), time)!,
      ]),
  );
  paint.shader = null;
  canvas.drawCircle(
    Offset(160 + 640 * time, 260 - 120 * (1 - (2 * time - 1).abs())),
    60,
    paint..color = const Color(0xffffe08a),
  );
  void hill(double top, double peak, Color color) => canvas.drawPath(
    Path()
      ..moveTo(0, top)
      ..quadraticBezierTo(peak, top - 220, width, top + 40)
      ..lineTo(width, height)
      ..lineTo(0, height),
    paint..color = color,
  );
  hill(500, 260, const Color(0xff4f7d6a));
  hill(590, 720, const Color(0xff2e5a4b));
  hill(680, 340, const Color(0xff1d3b33));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width.toInt(), height.toInt());
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return png!.buffer.asUint8List();
}

class _Device extends Device {
  const _Device(this.photos);

  final List<Uint8List> photos;

  @override
  Future<List<Uint8List>> pickPhotos() async => photos;
}

/// Lets real decoding and isolates finish until [until] shows.
Future<void> _settle(WidgetTester tester, Finder until) async {
  for (var i = 0; i < 200; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    if (i > 10 && until.evaluate().isNotEmpty) break;
  }
  expect(until, findsWidgets);
}

void main() {
  setUpAll(() async {
    await loadShotFonts();
    // The caption painter names no font, so stand Roboto in for the test one.
    final roboto = File(
      '${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts/Roboto-Bold.ttf',
    ).readAsBytesSync();
    for (final family in ['FlutterTest', 'Ahem']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(roboto)));
      await loader.load();
    }
  });

  testWidgets('screenshots', (tester) async {
    usePhone(tester);
    final folder = Directory.systemTemp.createTempSync('gif_shots');
    addTearDown(() => folder.deleteSync(recursive: true));
    final photos = <Uint8List>[];
    await tester.runAsync(() async {
      for (final time in [0.2, 0.4, 0.6, 0.8]) {
        photos.add(await _scene(time));
      }
      final library = GifLibrary(folder);
      for (final (i, time) in [0.95, 0.75, 0.5, 0.3, 0.1].indexed) {
        final record = GifRecord(
          name: 'gif_$i.gif',
          created: DateTime(2026, 12, 20 - i),
          width: 480,
          height: 360,
          bytes: 900000 + i * 150000,
        );
        library.file(record).writeAsBytesSync(await _scene(time));
        library.add(record);
      }
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          deviceProvider.overrideWithValue(_Device(photos)),
          libraryProvider.overrideWith((ref) async => GifLibrary(folder)),
        ],
        child: const App(),
      ),
    );
    await _settle(tester, find.byType(Image));
    await saveShot(tester, 'home');

    await tester.tap(find.byTooltip('From photos'));
    await _settle(tester, find.text('Crop'));
    await tester.tap(find.text('4:3'));
    await _settle(tester, find.text('960 × 720 px'));
    await saveShot(tester, 'crop');

    await tester.tap(find.byTooltip('Next'));
    await _settle(tester, find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField).first, 'Weekend hike');
    FocusManager.instance.primaryFocus?.unfocus();
    // Typing scrolled the list; show it from the top again.
    await tester.drag(find.text('Reverse'), const Offset(0, 900));
    await _settle(tester, find.textContaining('about ·', findRichText: true));
    await saveShot(tester, 'options');
    await tester.pumpWidget(const SizedBox());
  });
}
