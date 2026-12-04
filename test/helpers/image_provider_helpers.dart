import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// A valid, transparent 1x1 PNG.
final Uint8List kTransparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// Provider that loads successfully (Loaded state).
ImageProvider succeedingImageProvider() => MemoryImage(kTransparentPng);

/// Provider whose image never resolves (holds the Loading state).
///
/// The backing [Completer] is never completed, so no frame or error arrives.
class NeverCompletingImageProvider extends ImageProvider<Object> {
  NeverCompletingImageProvider();

  final Completer<ImageInfo> completer = Completer<ImageInfo>();

  @override
  Future<Object> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<Object>(this);

  @override
  ImageStreamCompleter loadImage(Object key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(completer.future);
}

/// Provider whose load fails, which triggers `Image.errorBuilder`.
class FailingImageProvider extends ImageProvider<Object> {
  FailingImageProvider();

  @override
  Future<Object> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<Object>(this);

  @override
  ImageStreamCompleter loadImage(Object key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        Future<ImageInfo>.error(Exception('image load failed')),
      );
}

/// Recording `ImageProviderFactory` (`ImageProvider Function(String url)`).
///
/// Every invocation records the requested URL, then delegates to [delegate]
/// (defaults to [succeedingImageProvider]). [callCount] is the "fetch started"
/// signal used by the preview tests.
class RecordingImageProviderFactory {
  RecordingImageProviderFactory([ImageProvider Function(String url)? delegate])
    : _delegate = delegate ?? ((_) => succeedingImageProvider());

  final ImageProvider Function(String url) _delegate;
  final List<String> requested = <String>[];

  int get callCount => requested.length;

  /// Pass as `imageProviderFactory:`. Tear-off is safe to hand out.
  ImageProvider call(String url) {
    requested.add(url);
    return _delegate(url);
  }

  void reset() => requested.clear();
}
