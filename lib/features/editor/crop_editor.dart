import 'package:flutter/material.dart';
import 'package:videotogif_core/videotogif_core.dart';

enum _Handle { move, topLeft, topRight, bottomLeft, bottomRight }

/// A picture with a crop frame that can be moved and resized by its corners.
class CropEditor extends StatefulWidget {
  const CropEditor({
    super.key,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.crop,
    required this.onChanged,
    required this.child,
    this.ratio,
  });

  final int sourceWidth;
  final int sourceHeight;
  final CropRect crop;

  /// Fixed width divided by height, or null for free.
  final double? ratio;
  final ValueChanged<CropRect> onChanged;
  final Widget child;

  @override
  State<CropEditor> createState() => _CropEditorState();
}

/// The crop after dragging a corner or the whole frame by ([dx], [dy]).
CropRect dragCrop(
  CropRect crop,
  int sourceWidth,
  int sourceHeight, {
  required bool left,
  required bool right,
  required bool top,
  required bool bottom,
  required double dx,
  required double dy,
  double? ratio,
}) {
  if (!left && !right && !top && !bottom) {
    return fitCrop(
      crop.copyWith(
        left: (crop.left + dx).round(),
        top: (crop.top + dy).round(),
      ),
      sourceWidth,
      sourceHeight,
    );
  }
  const minSide = 32;
  // The opposite corner stays where it is.
  final anchorX = left ? crop.left + crop.width : crop.left;
  final anchorY = top ? crop.top + crop.height : crop.top;
  final roomX = left ? anchorX : sourceWidth - anchorX;
  final roomY = top ? anchorY : sourceHeight - anchorY;
  var width = (crop.width + (left ? -dx : dx)).clamp(
    roomX < minSide ? roomX : minSide,
    roomX,
  );
  var height = (crop.height + (top ? -dy : dy)).clamp(
    roomY < minSide ? roomY : minSide,
    roomY,
  );
  if (ratio != null) {
    height = width / ratio;
    if (height > roomY) {
      height = roomY;
      width = height * ratio;
    }
  }
  final w = width.round().clamp(1, roomX);
  final h = height.round().clamp(1, roomY);
  return CropRect(
    left ? anchorX - w : anchorX,
    top ? anchorY - h : anchorY,
    w,
    h,
  );
}

class _CropEditorState extends State<CropEditor> {
  _Handle? _handle;
  late CropRect _start;
  Offset _from = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Center(
      child: AspectRatio(
        aspectRatio: widget.sourceWidth / widget.sourceHeight,
        child: LayoutBuilder(
          builder: (context, box) {
            final scale = box.maxWidth / widget.sourceWidth;
            final c = widget.crop;
            final rect = Rect.fromLTWH(
              c.left * scale,
              c.top * scale,
              c.width * scale,
              c.height * scale,
            );
            return GestureDetector(
              key: const Key('cropArea'),
              onPanDown: (details) {
                final p = details.localPosition;
                const reach = 32.0;
                final corners = {
                  _Handle.topLeft: rect.topLeft,
                  _Handle.topRight: rect.topRight,
                  _Handle.bottomLeft: rect.bottomLeft,
                  _Handle.bottomRight: rect.bottomRight,
                };
                _handle = rect.contains(p) ? _Handle.move : null;
                var best = reach;
                for (final e in corners.entries) {
                  final d = (e.value - p).distance;
                  if (d <= best) {
                    best = d;
                    _handle = e.key;
                  }
                }
                _start = c;
                _from = p;
              },
              onPanUpdate: (details) {
                final h = _handle;
                if (h == null) return;
                final delta = (details.localPosition - _from) / scale;
                widget.onChanged(
                  dragCrop(
                    _start,
                    widget.sourceWidth,
                    widget.sourceHeight,
                    left: h == _Handle.topLeft || h == _Handle.bottomLeft,
                    right: h == _Handle.topRight || h == _Handle.bottomRight,
                    top: h == _Handle.topLeft || h == _Handle.topRight,
                    bottom: h == _Handle.bottomLeft || h == _Handle.bottomRight,
                    dx: delta.dx,
                    dy: delta.dy,
                    ratio: widget.ratio,
                  ),
                );
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  widget.child,
                  CustomPaint(painter: _CropPainter(rect, accent)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CropPainter extends CustomPainter {
  _CropPainter(this.rect, this.color);

  final Rect rect;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(rect),
      Paint()..color = const Color(0x99000000),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color,
    );
    for (final corner in [
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
    ]) {
      canvas.drawCircle(corner, 8, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.rect != rect || old.color != color;
}
