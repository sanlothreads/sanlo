import 'package:flutter_test/flutter_test.dart';
import 'package:sanlo/features/admin/presentation/widgets/image_url_preview.dart';

void main() {
  group('normalizeImageUrl', () {
    test('trims leading and trailing whitespace', () {
      expect(
        normalizeImageUrl('  \n https://a.com/x.png \t'),
        'https://a.com/x.png',
      );
    });

    test('whitespace-only becomes empty', () {
      expect(normalizeImageUrl(' \n\t '), '');
    });
  });

  group('classifyImageUrl empty', () {
    for (final String raw in ['', ' ', '   ', '\n', ' \t\n ']) {
      test(
        '"${raw.replaceAll('\n', '\\n').replaceAll('\t', '\\t')}" is empty',
        () {
          expect(classifyImageUrl(raw), isA<ImageUrlEmpty>());
        },
      );
    }
  });

  group('classifyImageUrl valid', () {
    final Map<String, String> cases = {
      'https://example.com/a.png': 'https://example.com/a.png',
      'http://example.com/a.png': 'http://example.com/a.png',
      '  https://example.com/a.png  ': 'https://example.com/a.png',
      '\nhttps://example.com/a.png\n': 'https://example.com/a.png',
      'HTTPS://EXAMPLE.COM/a.png': 'HTTPS://EXAMPLE.COM/a.png',
    };
    cases.forEach((raw, expected) {
      test('accepts "${raw.replaceAll('\n', '\\n')}"', () {
        final result = classifyImageUrl(raw);
        expect(result, isA<ImageUrlValid>());
        expect((result as ImageUrlValid).normalized, expected);
        expect(result.normalized, raw.trim());
      });
    });
  });

  group('classifyImageUrl invalid', () {
    const List<String> cases = [
      'example.com/a.png',
      'www.example.com',
      'ftp://example.com/a.png',
      'javascript:alert(1)',
      'file:///etc/passwd',
      'data:image/png;base64,AAAA',
      'https://',
      'http://',
      'https:///a.png',
      'https://exa mple.com/a.png',
      'https://[bad',
      'http://:80/a.png',
      '://nothing',
    ];
    for (final String raw in cases) {
      test('rejects "$raw"', () {
        expect(classifyImageUrl(raw), isA<ImageUrlInvalid>());
      });
    }
  });
}
