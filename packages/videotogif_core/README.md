# videotogif_core

Core logic of the SanglimSoft Video to GIF app, in pure Dart with no dependencies.

- A streaming GIF89a encoder: LZW, endless looping, transparency, changed-area frames
- Median cut color reduction with a shared or per-frame palette and optional Floyd-Steinberg dithering
- A frame plan for trimming, speed and reverse, with GIF delays that do not drift
- Crop and output size math, and a file size estimate from sample frames
- Conversion settings as JSON

```dart
import 'dart:io';

import 'package:videotogif_core/videotogif_core.dart';

void convert(Iterable<GifFrame> frames) {
  final file = File('out.gif').openSync(mode: FileMode.write);
  final encoder = GifEncoder(width: 320, height: 240, onBytes: file.writeFromSync);
  frames.forEach(encoder.addFrame);
  encoder.finish();
  file.closeSync();
}
```

## Limits

- The package does not decode video or images; you supply RGBA frames.
- The output is at most 15 seconds and 50 frames per second.
- A frame uses at most 255 colors; one table entry is reserved for transparency.
- Transparency is on or off: alpha below 128 is transparent.
- Dithering changes the noise pattern between frames, which makes files larger.
- The size estimate treats every frame as a full picture and is usually high for still backgrounds.
- Encoding is single threaded; run it in an isolate.

## License

Apache-2.0. The SanglimSoft name, app names and icons are not included; see `NOTICE`.
