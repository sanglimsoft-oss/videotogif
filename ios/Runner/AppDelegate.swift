import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let frames = VideoFrames()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "app.videotogif/frames",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { [frames] call, result in
      frames.handle(call, result: result)
    }
  }
}

/// Reads single video frames as RGBA bytes.
final class VideoFrames {
  private let queue = DispatchQueue(label: "app.videotogif.frames", qos: .userInitiated)
  private var path: String?
  private var generator: AVAssetImageGenerator?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    queue.async {
      let value: Any
      do {
        value = try autoreleasepool { try self.run(call) }
      } catch {
        value = FlutterError(code: "video", message: error.localizedDescription, details: nil)
      }
      DispatchQueue.main.async { result(value) }
    }
  }

  private func open(_ next: String) -> AVAssetImageGenerator {
    if let generator = generator, path == next { return generator }
    let made = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: next)))
    made.appliesPreferredTrackTransform = true
    generator = made
    path = next
    return made
  }

  private func image(_ generator: AVAssetImageGenerator, _ ms: Int) throws -> CGImage {
    let time = CMTime(value: CMTimeValue(ms), timescale: 1000)
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    do {
      return try generator.copyCGImage(at: time, actualTime: nil)
    } catch {
      // Some files have no frame exactly there, mostly near the end.
      generator.requestedTimeToleranceBefore = .positiveInfinity
      generator.requestedTimeToleranceAfter = .positiveInfinity
      return try generator.copyCGImage(at: time, actualTime: nil)
    }
  }

  private func run(_ call: FlutterMethodCall) throws -> Any {
    guard let args = call.arguments as? [String: Any], let file = args["path"] as? String else {
      throw VideoError.invalid
    }
    let generator = open(file)
    func number(_ key: String) throws -> Int {
      guard let value = args[key] as? Int else { throw VideoError.invalid }
      return value
    }
    switch call.method {
    case "probe":
      let first = try image(generator, 0)
      let seconds = CMTimeGetSeconds(generator.asset.duration)
      guard seconds.isFinite else { throw VideoError.invalid }
      return ["width": first.width, "height": first.height, "durationMs": Int(seconds * 1000)]
    case "frame":
      let source = try image(generator, try number("timeMs"))
      let area = CGRect(
        x: try number("left"), y: try number("top"),
        width: try number("width"), height: try number("height"))
      let width = try number("outWidth")
      let height = try number("outHeight")
      guard let cropped = source.cropping(to: area) else { throw VideoError.invalid }
      var data = Data(count: width * height * 4)
      try data.withUnsafeMutableBytes { buffer in
        guard
          let context = CGContext(
            data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              | CGBitmapInfo.byteOrder32Big.rawValue)
        else { throw VideoError.invalid }
        context.interpolationQuality = .high
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))
      }
      return FlutterStandardTypedData(bytes: data)
    default:
      return FlutterMethodNotImplemented
    }
  }
}

enum VideoError: Error { case invalid }
