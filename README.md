# Video to GIF

Open-source app by SanglimSoft (SL 05) for iOS and Android. 한국어 이름: 동영상 GIF 만들기

Turn part of a video, or a set of photos, into a GIF. No ads, no watermark, no
account, no network access for your files.

| Recent GIFs | Crop | Options |
|---|---|---|
| <img src="docs/home.png" width="240" alt="Grid of recently made GIFs"> | <img src="docs/crop.png" width="240" alt="Crop area with fixed ratio choices"> | <img src="docs/options.png" width="240" alt="Size, timing and caption options"> |

## Features

- Pick up to 15 seconds of a video, or several photos
- Drag the crop area yourself, freely or at a fixed ratio
- Speed, reverse, frame rate, width (240–720 px), looping and dithering
- One or two lines of text on top of the picture
- Estimated file size before you make the GIF
- Recent GIFs, save to your photos, share

## Layout

- `lib/` — the Flutter app; video frames are read by small platform channels
  (`AVAssetImageGenerator` on iOS, `MediaMetadataRetriever` on Android)
- `packages/videotogif_core/` — GIF encoding, color reduction and frame
  planning in pure Dart

## Build

Requires Flutter 3.47 or later; iOS 15.0 or later.

```sh
flutter pub get
flutter run
flutter test
(cd packages/videotogif_core && dart pub get && dart test)
```

## License

Apache-2.0. The SanglimSoft name, the app name and the icons are not included; see `NOTICE`.
