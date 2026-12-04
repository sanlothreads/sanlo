import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glados/glados.dart'
    show AnyUtils, CombinableAny, Generator, IntAnys, any;

import 'package:sanlo/features/admin/presentation/widgets/image_url_preview.dart';

import '../../../../helpers/image_provider_helpers.dart';

// Glados drives input generation. `testWidgets` is needed for the widget tree,
// and Glados' own `test` runner only wraps plain `test`, so generators are
// sampled directly (`generator(random, size).value`) inside `testWidgets`.

const int _iterations = 120;

const List<String> _validPool = <String>[
  'https://example.com/a.png',
  'http://example.com',
  'HTTPS://Example.com/x.jpg',
  'https://cdn.example.org:8080/p/q.png?v=1',
];
const List<String> _invalidSchemePool = <String>[
  'ftp://example.com/a.png',
  'javascript:alert(1)',
  'file:///etc/passwd',
  'data:image/png;base64,AAAA',
  'example.com/a.png',
];
const List<String> _emptyHostPool = <String>[
  'https://',
  'https:///a.png',
  'http://:80/x',
];
const List<String> _malformedPool = <String>[
  'http://exa mple.com',
  'ht!tp://x',
  'https://[::1',
  'not a url',
];
const List<String> _emptyPool = <String>[''];
const List<String> _paddingPool = <String>['', ' ', '\t', '\n  '];

/// Text drawn from the pools, with optional whitespace padding on both sides.
Generator<String> _urlText() {
  final Generator<String> base = any.oneOf<String>(<Generator<String>>[
    any.choose(_validPool),
    any.choose(_invalidSchemePool),
    any.choose(_emptyHostPool),
    any.choose(_malformedPool),
    any.choose(_emptyPool),
    // whitespace-only text (normalizes to empty)
    any.choose(const <String>[' ', '   ', '\t\n']),
  ]);
  final Generator<String> pad = any.choose(_paddingPool);
  return any.combine3<String, String, String, String>(
    pad,
    base,
    pad,
    (String a, String b, String c) => '$a$b$c',
  );
}

bool _isValid(String text) => classifyImageUrl(text) is ImageUrlValid;

enum _Visible { placeholder, error, loading }

_Visible _visible(WidgetTester tester) {
  final bool placeholder = find
      .byIcon(Icons.image_outlined)
      .evaluate()
      .isNotEmpty;
  final bool error = find
      .byIcon(Icons.broken_image_outlined)
      .evaluate()
      .isNotEmpty;
  final bool loading = find
      .byType(CircularProgressIndicator)
      .evaluate()
      .isNotEmpty;
  final int count = <bool>[placeholder, error, loading].where((b) => b).length;
  expect(count, 1, reason: 'exactly one visual state must be shown');
  if (placeholder) return _Visible.placeholder;
  if (error) return _Visible.error;
  return _Visible.loading;
}

/// Expected visual state for settled [text] when valid URLs use a provider
/// that stays loading (`failing == false`) or fails (`failing == true`).
_Visible _expected(String text, {required bool failing}) {
  final ImageUrlEligibility e = classifyImageUrl(text);
  return switch (e) {
    ImageUrlEmpty() => _Visible.placeholder,
    ImageUrlInvalid() => _Visible.error,
    ImageUrlValid() => failing ? _Visible.error : _Visible.loading,
  };
}

Future<void> _mount(
  WidgetTester tester,
  TextEditingController controller,
  RecordingImageProviderFactory factory,
) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: ImageUrlPreview(
            controller: controller,
            imageProviderFactory: factory.call,
          ),
        ),
      ),
    ),
  );
}

RecordingImageProviderFactory _factory({required bool failing}) =>
    RecordingImageProviderFactory(
      (_) => failing ? FailingImageProvider() : NeverCompletingImageProvider(),
    );

void main() {
  group('Property 2', () {
    // Feature: product-image-url-preview, Property 2: Fetch happens only for valid URLs, and the visible state follows the normalized URL
    // Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 4.1, 5.2, 5.3

    testWidgets(
      'initial text: factory invoked iff valid; visible state follows the URL',
      (WidgetTester tester) async {
        final Random random = Random(2);
        final Generator<String> gen = _urlText();
        for (int i = 0; i < _iterations; i++) {
          final String text = gen(random, 10 + i).value;
          final bool failing = i.isOdd;
          final RecordingImageProviderFactory factory = _factory(
            failing: failing,
          );
          final TextEditingController controller = TextEditingController(
            text: text,
          );

          await _mount(tester, controller, factory);
          await tester.pump(const Duration(milliseconds: 1));
          await tester.pump(const Duration(milliseconds: 1));

          final String ctx = 'iteration $i, text=${text.codeUnits}';
          expect(factory.callCount, _isValid(text) ? 1 : 0, reason: ctx);
          if (_isValid(text)) {
            expect(factory.requested.single, text.trim(), reason: ctx);
          }
          expect(
            _visible(tester),
            _expected(text, failing: failing),
            reason: ctx,
          );

          await tester.pumpWidget(const SizedBox());
          controller.dispose();
        }
      },
    );

    testWidgets(
      'edited text: state and fetch update only after the 500 ms debounce',
      (WidgetTester tester) async {
        final Random random = Random(22);
        final Generator<String> gen = _urlText();
        for (int i = 0; i < _iterations; i++) {
          final String initial = gen(random, 10 + i).value;
          final String edited = gen(random, 10 + i).value;
          final bool failing = i.isOdd;
          final RecordingImageProviderFactory factory = _factory(
            failing: failing,
          );
          final TextEditingController controller = TextEditingController(
            text: initial,
          );

          await _mount(tester, controller, factory);
          await tester.pump(const Duration(milliseconds: 1));

          controller.text = edited;
          await tester.pump(const Duration(milliseconds: 498));

          final String ctx =
              'iteration $i, initial=${initial.codeUnits}, edited=${edited.codeUnits}';

          // Before the debounce elapses nothing has changed.
          expect(factory.callCount, _isValid(initial) ? 1 : 0, reason: ctx);
          expect(
            _visible(tester),
            _expected(initial, failing: failing),
            reason: ctx,
          );

          await tester.pump(const Duration(milliseconds: 2));
          await tester.pump(const Duration(milliseconds: 1));

          final bool same = initial.trim() == edited.trim();
          final List<String> expectedRequests = <String>[
            if (_isValid(initial)) initial.trim(),
            if (_isValid(edited) && !same) edited.trim(),
          ];
          expect(factory.requested, expectedRequests, reason: ctx);
          expect(
            _visible(tester),
            _expected(edited, failing: failing),
            reason: ctx,
          );

          await tester.pumpWidget(const SizedBox());
          controller.dispose();
        }
      },
    );

    testWidgets('clearing a previously valid URL returns to Placeholder', (
      WidgetTester tester,
    ) async {
      final Random random = Random(222);
      final Generator<String> gen = any
          .combine3<String, String, String, String>(
            any.choose(_paddingPool),
            any.choose(_validPool),
            any.choose(_paddingPool),
            (String a, String b, String c) => '$a$b$c',
          );
      final Generator<String> blank = any.choose(const <String>[
        '',
        ' ',
        '\t\n',
      ]);
      for (int i = 0; i < _iterations; i++) {
        final String valid = gen(random, 10 + i).value;
        final String cleared = blank(random, 10).value;
        final RecordingImageProviderFactory factory = _factory(
          failing: i.isOdd,
        );
        final TextEditingController controller = TextEditingController(
          text: valid,
        );

        await _mount(tester, controller, factory);
        await tester.pump(const Duration(milliseconds: 1));
        expect(factory.callCount, 1, reason: 'iteration $i');
        expect(_visible(tester), isNot(_Visible.placeholder));

        controller.text = cleared;
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 1));

        expect(_visible(tester), _Visible.placeholder, reason: 'iteration $i');
        expect(factory.callCount, 1, reason: 'no fetch when clearing');

        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      }
    });
  });

  group('Property 3', () {
    // Feature: product-image-url-preview, Property 3: Debounce coalesces edits
    // Validates: Requirements 2.1, 2.2

    testWidgets('edits closer than 500 ms apart coalesce into one evaluation', (
      WidgetTester tester,
    ) async {
      final Random random = Random(3);
      final Generator<String> gen = _urlText();
      final Generator<int> editCount = any.intInRange(2, 8);
      final Generator<int> gapMs = any.intInRange(1, 500); // 1..499

      for (int i = 0; i < _iterations; i++) {
        final String initial = gen(random, 10 + i).value;
        final bool failing = i.isOdd;
        final RecordingImageProviderFactory factory = _factory(
          failing: failing,
        );
        final TextEditingController controller = TextEditingController(
          text: initial,
        );

        await _mount(tester, controller, factory);
        await tester.pump(const Duration(milliseconds: 1));

        final int initialCalls = factory.callCount;
        final _Visible initialVisible = _visible(tester);

        // Build edits whose normalized text differs from the previous one,
        // so every edit is a real change that restarts the debounce.
        final int n = editCount(random, 10).value;
        final List<String> edits = <String>[];
        String previous = initial.trim();
        int guard = 0;
        while (edits.length < n && guard++ < 200) {
          final String next = gen(random, 10 + i).value;
          if (next.trim() == previous) continue;
          edits.add(next);
          previous = next.trim();
        }
        expect(edits, isNotEmpty);

        final String ctx =
            'iteration $i, initial=${initial.codeUnits}, edits=${edits.map((e) => e.codeUnits).toList()}';

        for (int k = 0; k < edits.length; k++) {
          controller.text = edits[k];
          if (k < edits.length - 1) {
            // Gap before the next edit is under 500 ms.
            await tester.pump(Duration(milliseconds: gapMs(random, 10).value));
            expect(factory.callCount, initialCalls, reason: ctx);
            expect(_visible(tester), initialVisible, reason: ctx);
          }
        }

        // 499 ms after the last edit: still nothing.
        await tester.pump(const Duration(milliseconds: 499));
        expect(factory.callCount, initialCalls, reason: ctx);
        expect(_visible(tester), initialVisible, reason: ctx);

        // 500 ms after the last edit: final text is committed.
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump(const Duration(milliseconds: 1));

        final String finalText = edits.last;
        final bool fetch =
            _isValid(finalText) && finalText.trim() != initial.trim();
        expect(factory.callCount - initialCalls, fetch ? 1 : 0, reason: ctx);
        if (fetch) {
          expect(factory.requested.last, finalText.trim(), reason: ctx);
        }
        expect(
          _visible(tester),
          _expected(finalText, failing: failing),
          reason: ctx,
        );

        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      }
    });
  });

  group('Property 7', () {
    // Feature: product-image-url-preview, Property 7: Equivalent text does not refetch
    // Validates: Requirements 2.2, 6.3

    testWidgets(
      'whitespace changes and edit-and-revert leave fetch count and visible state unchanged',
      (WidgetTester tester) async {
        final Random random = Random(7);
        final Generator<String> validGen = any
            .combine3<String, String, String, String>(
              any.choose(_paddingPool),
              any.choose(_validPool),
              any.choose(_paddingPool),
              (String a, String b, String c) => '$a$b$c',
            );
        final Generator<String> pad = any.choose(_paddingPool);
        final Generator<String> otherGen = _urlText();
        final Generator<int> stepCount = any.intInRange(1, 6);
        final Generator<int> gapMs = any.intInRange(1, 500); // 1..499
        final Generator<int> kind = any.intInRange(0, 2); // 0 or 1

        for (int i = 0; i < _iterations; i++) {
          final String initial = validGen(random, 10 + i).value;
          final String u = initial.trim();
          final bool failing = i.isOdd;
          final RecordingImageProviderFactory factory = _factory(
            failing: failing,
          );
          final TextEditingController controller = TextEditingController(
            text: initial,
          );

          await _mount(tester, controller, factory);
          await tester.pump(const Duration(milliseconds: 1));
          await tester.pump(const Duration(milliseconds: 1));

          // Settled on a valid URL.
          expect(factory.callCount, 1, reason: 'iteration $i');
          final _Visible settled = _visible(tester);
          expect(settled, _expected(initial, failing: failing));

          final int steps = stepCount(random, 10).value;
          final List<String> log = <String>[];
          for (int s = 0; s < steps; s++) {
            if (kind(random, 10).value == 0) {
              // Whitespace-only change: same normalized URL.
              final String padded =
                  '${pad(random, 10).value}$u${pad(random, 10).value}';
              log.add('pad:${padded.codeUnits}');
              controller.text = padded;
              await tester.pump(
                Duration(milliseconds: gapMs(random, 10).value),
              );
            } else {
              // Edit to something else, then revert inside the debounce window.
              final String other = otherGen(random, 10 + i).value;
              log.add('detour:${other.codeUnits}');
              controller.text = other;
              await tester.pump(
                Duration(milliseconds: gapMs(random, 10).value),
              );
              final String reverted =
                  '${pad(random, 10).value}$u${pad(random, 10).value}';
              controller.text = reverted;
              await tester.pump(
                Duration(milliseconds: gapMs(random, 10).value),
              );
            }
          }

          // Pump well beyond the debounce so any pending commit has run.
          await tester.pump(const Duration(milliseconds: 600));
          await tester.pump(const Duration(milliseconds: 1));

          final String ctx = 'iteration $i, initial=${initial.codeUnits}, $log';
          expect(factory.callCount, 1, reason: ctx);
          expect(factory.requested, <String>[u], reason: ctx);
          expect(_visible(tester), settled, reason: ctx);

          await tester.pumpWidget(const SizedBox());
          controller.dispose();
        }
      },
    );
  });
}
