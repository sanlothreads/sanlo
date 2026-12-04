import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/image_placeholder.dart';

/// Result of evaluating the text of an image URL field.
sealed class ImageUrlEligibility {
  const ImageUrlEligibility();
}

/// Normalized URL is empty.
class ImageUrlEmpty extends ImageUrlEligibility {
  const ImageUrlEmpty();
}

/// Normalized URL is non-empty but not a valid image URL.
class ImageUrlInvalid extends ImageUrlEligibility {
  const ImageUrlInvalid();
}

/// Normalized URL is a valid image URL (absolute http/https with a host).
class ImageUrlValid extends ImageUrlEligibility {
  const ImageUrlValid(this.normalized);

  /// Trimmed text, used as the dedup key.
  final String normalized;
}

/// Builds the [ImageProvider] used to fetch a preview for [url].
typedef ImageProviderFactory = ImageProvider Function(String url);

/// Removes leading and trailing whitespace.
String normalizeImageUrl(String raw) => raw.trim();

final RegExp _whitespace = RegExp(r'\s');

/// Classifies [raw] as empty, invalid, or valid. Never throws.
///
/// The trimmed text is invalid if it contains any whitespace character,
/// because a URL cannot hold raw whitespace (`Uri.tryParse` tolerates it in
/// the host, so it is rejected explicitly).
ImageUrlEligibility classifyImageUrl(String raw) {
  final String url = normalizeImageUrl(raw);
  if (url.isEmpty) return const ImageUrlEmpty();
  if (_whitespace.hasMatch(url)) return const ImageUrlInvalid();
  final Uri? uri = Uri.tryParse(url);
  final bool ok =
      uri != null &&
      uri.hasScheme &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
  return ok ? ImageUrlValid(url) : const ImageUrlInvalid();
}

/// Square thumbnail that previews the image behind the URL held by
/// [controller]. Text changes are debounced; only valid http/https URLs are
/// fetched.
class ImageUrlPreview extends StatefulWidget {
  const ImageUrlPreview({
    super.key,
    required this.controller,
    this.size = 52,
    this.debounce = const Duration(milliseconds: 500),
    this.imageProviderFactory,
  });

  final TextEditingController controller;

  /// Width and height of the thumbnail (kept within 48..56 by callers).
  final double size;

  /// Quiet period after the last text change before the preview updates.
  final Duration debounce;

  /// Overrides how the image is fetched. Defaults to a [NetworkImage]
  /// wrapped in a [ResizeImage] for thumbnail-sized decoding.
  final ImageProviderFactory? imageProviderFactory;

  @override
  State<ImageUrlPreview> createState() => _ImageUrlPreviewState();
}

class _ImageUrlPreviewState extends State<ImageUrlPreview> {
  Timer? _timer;
  late String _lastSeen;
  late String _committed;
  late ImageUrlEligibility _eligibility;
  ImageProvider? _provider;

  @override
  void initState() {
    super.initState();
    _evaluateInitial();
    widget.controller.addListener(_onChanged);
  }

  void _evaluateInitial() {
    _lastSeen = _committed = normalizeImageUrl(widget.controller.text);
    _applyCommitted();
  }

  void _applyCommitted() {
    _eligibility = classifyImageUrl(_committed);
    _provider = _eligibility is ImageUrlValid
        ? _createProvider(_committed)
        : null;
  }

  ImageProvider _createProvider(String url) {
    final ImageProviderFactory? factory = widget.imageProviderFactory;
    if (factory != null) return factory(url);
    return ResizeImage(NetworkImage(url), width: (widget.size * 3).ceil());
  }

  void _onChanged() {
    final String next = normalizeImageUrl(widget.controller.text);
    if (next == _lastSeen) return;
    _lastSeen = next;
    _timer?.cancel();
    _timer = Timer(widget.debounce, () => _commit(next));
  }

  void _commit(String next) {
    if (!mounted || next == _committed) return;
    setState(() {
      _committed = next;
      _applyCommitted();
    });
  }

  @override
  void didUpdateWidget(covariant ImageUrlPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onChanged);
      _timer?.cancel();
      _evaluateInitial();
      widget.controller.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  Widget _box({required Widget child, Color color = AppColors.surfaceMuted}) {
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(color: color, borderRadius: AppRadius.smAll),
      alignment: Alignment.center,
      child: child,
    );
  }

  Widget _placeholder() => Semantics(
    label: 'Image preview',
    image: true,
    child: ExcludeSemantics(
      child: ImagePlaceholder(
        icon: Icons.image_outlined,
        backgroundColor: AppColors.surfaceMuted,
        foregroundColor: AppColors.textTertiary,
        borderRadius: AppRadius.smAll,
        width: widget.size,
        height: widget.size,
      ),
    ),
  );

  Widget _error() => Semantics(
    label: 'Image preview unavailable',
    image: true,
    child: ExcludeSemantics(
      child: ImagePlaceholder(
        icon: Icons.broken_image_outlined,
        backgroundColor: AppColors.errorBg,
        foregroundColor: AppColors.error,
        borderRadius: AppRadius.smAll,
        width: widget.size,
        height: widget.size,
      ),
    ),
  );

  Widget _loading() => Semantics(
    label: 'Loading image preview',
    image: true,
    child: ExcludeSemantics(
      child: _box(
        child: const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.primary,
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ImageProvider? provider = _provider;
    if (_eligibility is ImageUrlEmpty) return _placeholder();
    if (_eligibility is ImageUrlInvalid || provider == null) return _error();

    return ClipRRect(
      borderRadius: AppRadius.smAll,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Image(
          key: ValueKey<String>(_committed),
          image: provider,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (frame == null && !wasSynchronouslyLoaded) return _loading();
            return Semantics(label: 'Image preview', image: true, child: child);
          },
          errorBuilder: (context, error, stackTrace) => _error(),
        ),
      ),
    );
  }
}
