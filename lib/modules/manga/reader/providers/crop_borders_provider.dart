import 'dart:async';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:watchtower/modules/manga/reader/u_chap_data_preload.dart';
import 'package:watchtower/src/rust/api/image.dart';
import 'package:watchtower/src/rust/frb_generated.dart';
import 'package:watchtower/utils/extensions/others.dart';
import 'package:watchtower/utils/headers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
part 'crop_borders_provider.g.dart';

@Riverpod(keepAlive: false)
Future<Uint8List?> cropBorders(
  Ref ref, {
  required UChapDataPreload data,
  required bool cropBorder,
}) async {
  Uint8List? imageBytes;

  if (cropBorder) {
    // Pass the same extension headers the reader renders with, so the bytes
    // are read from the very cache entry the page already wrote instead of
    // re-fetching the image over the network.
    final manga = data.chapter?.manga.value;
    imageBytes = await data.getImageBytesWith(
      headers: manga == null
          ? null
          : ref.read(
              headersProvider(
                source: manga.source!,
                lang: manga.lang!,
                sourceId: manga.sourceId,
              ),
            ),
      sourceId: manga?.sourceId,
    );

    if (imageBytes == null) {
      return null;
    }

    return imgCropIsolate.process(imageBytes);
  }
  return null;
}

class ImageCropIsolate {
  bool _isRunning = false;
  Isolate? _rustIsolate;
  ReceivePort? _receivePort;
  SendPort? _sendPort;

  /// In-flight start, so the deferred startup call and a first `process()`
  /// racing it spawn a single isolate instead of two.
  Future<void>? _startFuture;

  Future<void> start() {
    if (_isRunning) return Future.value();
    return _startFuture ??= _start().whenComplete(() {
      _startFuture = null;
    });
  }

  Future<void> _start() async {
    try {
      await _initRustIsolate();
    } catch (_) {
      await stop();
    }
  }

  Future<void> _initRustIsolate() async {
    _receivePort = ReceivePort();
    final errorPort = ReceivePort();

    _rustIsolate = await Isolate.spawn(
      _rustIsolateEntryPoint,
      _receivePort!.sendPort,
      onError: errorPort.sendPort,
      errorsAreFatal: true,
    );

    final completer = Completer<SendPort>();

    errorPort.listen((error) {
      if (!completer.isCompleted) {
        completer.completeError(
          StateError('Crop isolate crashed: $error'),
        );
      }
      errorPort.close();
    });

    _receivePort!.listen((message) {
      if (message is SendPort) {
        if (!completer.isCompleted) completer.complete(message);
      }
    });

    try {
      _sendPort = await completer.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () =>
            throw StateError('Crop isolate handshake timed out'),
      );
    } finally {
      errorPort.close();
    }
    _isRunning = true;
  }

  static Future<void> _rustIsolateEntryPoint(SendPort mainSendPort) async {
    await RustLib.init();

    final receivePort = ReceivePort();
    mainSendPort.send(receivePort.sendPort);
    receivePort.listen((message) async {
      if (message is Map<String, dynamic>) {
        try {
          final imageBytes = message['imageBytes'] as Uint8List;
          final responsePort = message['responsePort'] as SendPort;

          final croppedImage = processCropImage(image: imageBytes);

          responsePort.send({'success': true, 'data': croppedImage});
        } catch (e) {
          final responsePort = message['responsePort'] as SendPort;
          responsePort.send({'success': false, 'error': e.toString()});
        }
      } else if (message == 'dispose') {
        RustLib.dispose();
        receivePort.close();
      }
    });
  }

  Future<Uint8List?> process(Uint8List imageBytes) async {
    await start();
    if (_sendPort == null) {
      if (kDebugMode) {
        if (kDebugMode) print('Image crop isolate is not running');
      }
      return null;
    }

    final responsePort = ReceivePort();
    final completer = Completer<Uint8List?>();

    responsePort.listen((response) {
      responsePort.close();
      if (response is Map<String, dynamic>) {
        if (response['success'] == true) {
          completer.complete(response['data'] as Uint8List);
        } else {
          if (kDebugMode) {
            if (kDebugMode) print('Image cropping failed: ${response['error']}');
          }
          completer.complete(Future.value(null));
        }
      }
    });

    _sendPort!.send({
      'imageBytes': imageBytes,
      'responsePort': responsePort.sendPort,
    });

    try {
      // A crashed Rust isolate never answers. Without a timeout the reader
      // would await this future forever and leave every page uncropped.
      return await completer.future.timeout(const Duration(seconds: 20));
    } on TimeoutException {
      responsePort.close();
      await stop();
      return null;
    }
  }

  Future<void> stop() async {
    if (!_isRunning) {
      return;
    }

    _sendPort?.send('dispose');
    _rustIsolate?.kill(priority: Isolate.immediate);
    _receivePort?.close();
    _sendPort = null;
    _rustIsolate = null;
    _receivePort = null;
    _isRunning = false;
  }
}

final imgCropIsolate = ImageCropIsolate();
