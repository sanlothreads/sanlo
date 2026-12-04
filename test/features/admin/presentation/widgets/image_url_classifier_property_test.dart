import 'package:flutter_test/flutter_test.dart' as ft show expect;
import 'package:glados/glados.dart';
import 'package:sanlo/features/admin/presentation/widgets/image_url_preview.dart';

const List<String> _fragments = <String>[
  'http',
  'https',
  'ftp',
  'file',
  'javascript',
  'HTTP',
  '://',
  ':',
  '//',
  '/',
  '?',
  '#',
  '.',
  '-',
  '%',
  '%zz',
  '[',
  ']',
  'example',
  'example.com',
  'localhost',
  '192.168.0.1',
  'a b',
  'path',
  'img.png',
  'a=1&b=2',
  ' ',
  '\t',
  '\n',
  '',
  'é',
  '日本',
];

const List<String> _whitespace = <String>[
  ' ',
  '\t',
  '\n',
  '\r',
  '\u00a0',
  '\u2003',
  '\u3000',
];

extension _Gens on Any {
  /// Strings assembled from URL-like fragments (schemes, hosts, paths, junk).
  Generator<String> get urlish => any
      .list(any.choose(_fragments))
      .map((List<String> parts) => parts.join());

  Generator<String> get padding => any
      .list(any.choose(_whitespace))
      .map((List<String> parts) => parts.join());
}

bool _sameClassification(ImageUrlEligibility a, ImageUrlEligibility b) {
  if (a is ImageUrlEmpty && b is ImageUrlEmpty) return true;
  if (a is ImageUrlInvalid && b is ImageUrlInvalid) return true;
  if (a is ImageUrlValid && b is ImageUrlValid) {
    return a.normalized == b.normalized;
  }
  return false;
}

void main() {
  final ExploreConfig config = ExploreConfig(numRuns: 200);

  // Feature: product-image-url-preview, Property 1: Classification depends only on the trimmed text
  // **Validates: Requirements 3.1, 3.4, 4.1, 4.2, 4.3, 4.4**
  Glados3<String, String, String>(
    any.urlish,
    any.padding,
    any.padding,
    config,
  ).test(
    'padding does not change classification; result matches trimmed text rules',
    (String s, String p, String q) {
      final ImageUrlEligibility base = classifyImageUrl(s);
      final ImageUrlEligibility padded = classifyImageUrl('$p$s$q');
      ft.expect(_sameClassification(base, padded), isTrue);

      final String trimmed = s.trim();
      final Uri? uri = Uri.tryParse(trimmed);
      final bool shouldBeValid =
          trimmed.isNotEmpty &&
          !trimmed.contains(RegExp(r'\s')) &&
          uri != null &&
          uri.isAbsolute &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
          uri.host.isNotEmpty;

      ft.expect(base is ImageUrlEmpty, trimmed.isEmpty);
      ft.expect(base is ImageUrlValid, shouldBeValid);
      ft.expect(base is ImageUrlInvalid, trimmed.isNotEmpty && !shouldBeValid);
      if (base is ImageUrlValid) {
        ft.expect(base.normalized, trimmed);
      }
    },
  );

  // Feature: product-image-url-preview, Property 1: Classification depends only on the trimmed text
  // **Validates: Requirements 4.4**
  Glados<String>(any.letterOrDigits, config).test(
    'never throws for arbitrary strings',
    (String s) {
      ft.expect(() => classifyImageUrl(s), returnsNormally);
    },
  );
}
