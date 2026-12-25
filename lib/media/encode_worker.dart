import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:videotogif_core/videotogif_core.dart';

import 'captions.dart';

typedef _Init = ({
  SendPort reply,
  String path,
  int width,
  int height,
  List<int>? colors,
  bool dither,
  bool loop,
  Uint8List? layer,
});

/// Runs the GIF encoder in its own isolate, one frame at a time.
class EncodeWorker {
  EncodeWorker._(this._isolate, this._replies, this._commands);

  static Future<EncodeWorker> start({
    required String path,
    required PixelSize size,
    required GifPalette? palette,
    required bool dither,
    required bool loop,
    required Uint8List? layer,
  }) async {
    final port = ReceivePort();
    final replies = StreamIterator<Object?>(port);
    final isolate = await Isolate.spawn<_Init>(_run, (
      reply: port.sendPort,
      path: path,
      width: size.width,
      height: size.height,
      colors: palette?.colors,
      dither: dither,
      loop: loop,
      layer: layer,
    ), onExit: port.sendPort);
    await replies.moveNext();
    final first = replies.current;
    if (first is! SendPort) {
      port.close();
      throw _failure(first);
    }
    return EncodeWorker._(isolate, replies, first);
  }

  final Isolate _isolate;
  final StreamIterator<Object?> _replies;
  final SendPort _commands;

  /// Encodes one frame; completes when the worker is ready for the next.
  Future<void> add(Uint8List rgba, int delayCs) async {
    _commands.send((TransferableTypedData.fromList([rgba]), delayCs));
    await _next();
  }

  /// Writes the trailer and returns the file size.
  Future<int> finish() async {
    _commands.send(null);
    return await _next() as int;
  }

  Future<Object?> _next() async {
    if (!await _replies.moveNext()) throw StateError('Encoder stopped.');
    final reply = _replies.current;
    if (reply == null || reply is String || reply is _DiskError) {
      throw _failure(reply);
    }
    return reply;
  }

  static Object _failure(Object? reply) => reply is _DiskError
      ? FileSystemException(reply.message, null, OSError('', reply.code))
      : StateError(reply?.toString() ?? 'Encoder stopped.');

  void dispose() {
    _isolate.kill(priority: Isolate.immediate);
    _replies.cancel();
  }

  static Future<void> _run(_Init init) async {
    final commands = ReceivePort();
    RandomAccessFile? file;
    try {
      file = File(init.path).openSync(mode: FileMode.write);
      final colors = init.colors;
      final encoder = GifEncoder(
        width: init.width,
        height: init.height,
        palette: colors == null ? null : GifPalette(colors),
        dither: init.dither,
        loopCount: init.loop ? 0 : null,
        onBytes: file.writeFromSync,
      );
      init.reply.send(commands.sendPort);
      await for (final message in commands) {
        if (message == null) break;
        final (data, delayCs) = message as (TransferableTypedData, int);
        final rgba = data.materialize().asUint8List();
        final layer = init.layer;
        if (layer != null) composite(rgba, layer);
        encoder.addFrame(
          GifFrame(
            rgba: rgba,
            width: init.width,
            height: init.height,
            delayCs: delayCs,
          ),
        );
        init.reply.send(true);
      }
      encoder.finish();
      file.flushSync();
      final length = file.lengthSync();
      // Closed before replying: the isolate is killed once the reply arrives.
      file.closeSync();
      file = null;
      init.reply.send(length);
    } on FileSystemException catch (error) {
      init.reply.send(_DiskError(error.message, error.osError?.errorCode ?? 0));
    } catch (error) {
      init.reply.send('$error');
    } finally {
      commands.close();
      file?.closeSync();
    }
  }
}

class _DiskError {
  _DiskError(this.message, this.code);

  final String message;
  final int code;
}
