import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:videotogif_core/videotogif_core.dart';

enum CaptionPosition { top, middle, bottom }

/// A line of text drawn over every frame.
class Caption {
  const Caption({
    this.text = '',
    this.position = CaptionPosition.bottom,
    this.scale = 0.09,
    this.dark = false,
  });

  final String text;
  final CaptionPosition position;

  /// Font size as a fraction of the picture width.
  final double scale;

  /// Black text with a white edge instead of white with a black edge.
  final bool dark;

  Caption copyWith({
    String? text,
    CaptionPosition? position,
    double? scale,
    bool? dark,
  }) => Caption(
    text: text ?? this.text,
    position: position ?? this.position,
    scale: scale ?? this.scale,
    dark: dark ?? this.dark,
  );
}

/// Draws [captions] on a picture of [size]; used by preview and export alike.
void paintCaptions(Canvas canvas, Size size, List<Caption> captions) {
  for (final caption in captions) {
    final text = caption.text.trim();
    if (text.isEmpty) continue;
    final fontSize = size.width * caption.scale;
    final fill = caption.dark
        ? const Color(0xff000000)
        : const Color(0xffffffff);
    final edge = caption.dark
        ? const Color(0xffffffff)
        : const Color(0xff000000);
    TextPainter build(Paint? stroke) => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Roboto',
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          height: 1.15,
          color: stroke == null ? fill : null,
          foreground: stroke,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 3,
      ellipsis: '…',
    )..layout(minWidth: size.width * 0.94, maxWidth: size.width * 0.94);
    final outline = build(
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = fontSize * 0.14
        ..strokeJoin = StrokeJoin.round
        ..color = edge,
    );
    final body = build(null);
    final margin = size.height * 0.03;
    final top = switch (caption.position) {
      CaptionPosition.top => margin,
      CaptionPosition.middle => (size.height - body.height) / 2,
      CaptionPosition.bottom => size.height - body.height - margin,
    };
    final offset = Offset(size.width * 0.03, top);
    outline.paint(canvas, offset);
    body.paint(canvas, offset);
    outline.dispose();
    body.dispose();
  }
}

/// The captions as a premultiplied RGBA layer, or null if there is no text.
Future<Uint8List?> renderCaptionLayer(
  List<Caption> captions,
  PixelSize size,
) async {
  if (captions.every((c) => c.text.trim().isEmpty)) return null;
  final recorder = ui.PictureRecorder();
  paintCaptions(
    Canvas(recorder),
    Size(size.width.toDouble(), size.height.toDouble()),
    captions,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width, size.height);
  final data = await image.toByteData();
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

/// Blends a premultiplied [layer] onto [frame] in place.
void composite(Uint8List frame, Uint8List layer) {
  for (var i = 0; i < frame.length; i += 4) {
    final alpha = layer[i + 3];
    if (alpha == 0) continue;
    final rest = 255 - alpha;
    for (var c = 0; c < 4; c++) {
      final v = layer[i + c] + (frame[i + c] * rest + 127) ~/ 255;
      frame[i + c] = v > 255 ? 255 : v;
    }
  }
}
