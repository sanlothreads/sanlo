import 'dart:math';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glados/glados.dart'
    show AnyUtils, Generator, any;
import 'package:sanlo/features/admin/domain/entities/admin_product.dart';
import 'package:sanlo/features/admin/presentation/cubit/admin_products_cubit.dart';
import 'package:sanlo/features/admin/presentation/cubit/admin_products_state.dart';
import 'package:sanlo/features/admin/presentation/screens/admin_product_form_screen.dart';
import 'package:sanlo/features/admin/presentation/widgets/image_url_preview.dart';
import 'package:sanlo/features/catalog/domain/entities/category.dart';

import '../../../../helpers/image_provider_helpers.dart';

// Glados drives input generation. Its own `test` runner only wraps plain
// `test`, so generators are sampled directly (`generator(random, size).value`)
// inside `testWidgets` with a seeded Random.

class _MockAdminProductsCubit extends MockCubit<AdminProductsState>
    implements AdminProductsCubit {}

const int _iterations = 100;

AdminProduct _product(List<String> urls) => AdminProduct(
  id: 'p1',
  name: 'Blouse',
  category: CategoryKind.women,
  priceInr: 999,
  stitchDays: 3,
  rating: 4.5,
  photoCount: urls.length,
  visibility: ProductVisibility.live,
  imageUrls: urls,
);

final Finder _previews = find.byType(ImageUrlPreview);
final Finder _urlFields = find.byWidgetPredicate(
  (Widget w) =>
      w is TextField &&
      (w.decoration?.hintText?.startsWith('Image URL') ?? false),
);

const List<String> _editPool = <String>[
  'https://example.com/edited.png',
  'HTTPS://Example.com/x.jpg',
  'ftp://example.com/a.png',
  'javascript:alert(1)',
  'https://',
  'http://exa mple.com',
  'not a url',
  '',
  '   ',
  '  https://example.com/padded.png \n',
];

/// Row URL kinds: valid (loading), valid-but-failing, invalid, empty.
String _rowUrl(int row, int kind) => switch (kind) {
  0 => 'https://example.com/row$row.png',
  1 => 'https://example.com/fail$row.png',
  2 => 'not a url $row',
  _ => '',
};

/// Visible state of one preview, as a comparable string.
String _snapshot(int i) {
  final Finder p = _previews.at(i);
  bool has(Finder f) =>
      find.descendant(of: p, matching: f).evaluate().isNotEmpty;
  return <String>[
    if (has(find.byIcon(Icons.image_outlined))) 'placeholder',
    if (has(find.byIcon(Icons.broken_image_outlined))) 'error',
    if (has(find.byType(CircularProgressIndicator))) 'loading',
  ].join(',');
}

void main() {
  late _MockAdminProductsCubit cubit;

  setUp(() {
    cubit = _MockAdminProductsCubit();
  });

  group('Property 4', () {
    // Feature: product-image-url-preview, Property 4: Edits are isolated per row
    // Validates: Requirements 2.3

    testWidgets(
      'editing one row leaves every other row preview and fetch count unchanged',
      (WidgetTester tester) async {
        final Random random = Random(4);
        final Generator<int> rowCount = any.choose(const <int>[2, 3, 4, 5, 6]);
        final Generator<int> kind = any.choose(const <int>[0, 1, 2, 3]);
        final Generator<int> pick = any.choose(
          List<int>.generate(60, (int i) => i),
        );
        final Generator<String> edit = any.choose(_editPool);

        tester.view.physicalSize = const Size(1000, 4000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        for (int it = 0; it < _iterations; it++) {
          final int n = rowCount(random, 10).value;
          final List<String> urls = <String>[
            for (int r = 0; r < n; r++) _rowUrl(r, kind(random, 10).value),
          ];
          final int edited = pick(random, 10).value % n;
          final String newText = edit(random, 10).value;
          final String ctx =
              'iteration $it, urls=$urls, edited=$edited, text=${newText.codeUnits}';

          final RecordingImageProviderFactory factory =
              RecordingImageProviderFactory(
                (String url) => url.contains('/fail')
                    ? FailingImageProvider()
                    : NeverCompletingImageProvider(),
              );

          await tester.pumpWidget(
            MaterialApp(
              home: BlocProvider<AdminProductsCubit>.value(
                value: cubit,
                child: AdminProductFormScreen(
                  product: _product(urls),
                  onDone: () {},
                  imageProviderFactory: factory.call,
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump();

          expect(_previews, findsNWidgets(n), reason: ctx);

          final List<String> before = <String>[
            for (int r = 0; r < n; r++) _snapshot(r),
          ];
          int otherCalls() => factory.requested
              .where((String u) => u.contains('/row') || u.contains('/fail'))
              .where(
                (String u) =>
                    !u.endsWith('row$edited.png') &&
                    !u.endsWith('fail$edited.png'),
              )
              .length;
          final int callsBefore = otherCalls();

          await tester.enterText(_urlFields.at(edited), newText);

          // Check both mid-debounce and after the debounce has elapsed.
          for (final Duration d in const <Duration>[
            Duration(milliseconds: 300),
            Duration(milliseconds: 400),
          ]) {
            await tester.pump(d);
            for (int r = 0; r < n; r++) {
              if (r == edited) continue;
              expect(_snapshot(r), before[r], reason: '$ctx, row $r');
            }
            expect(otherCalls(), callsBefore, reason: ctx);
          }

          await tester.pumpWidget(const SizedBox());
        }
      },
    );
  });

  group('Property 5', () {
    // Feature: product-image-url-preview, Property 5: Disposal cancels pending work
    // Validates: Requirements 2.4

    testWidgets(
      'removing the row or unmounting the form cancels a pending debounce',
      (WidgetTester tester) async {
        final Random random = Random(5);
        final Generator<int> rowCount = any.choose(const <int>[2, 3, 4, 5, 6]);
        final Generator<int> kind = any.choose(const <int>[0, 1, 2, 3]);
        final Generator<int> pick = any.choose(
          List<int>.generate(60, (int i) => i),
        );
        final Generator<int> elapsedMs = any.choose(
          List<int>.generate(49, (int i) => 10 + i * 10), // 10..490
        );
        final Generator<int> afterMs = any.choose(
          List<int>.generate(20, (int i) => 501 + i * 100), // 501..2401
        );

        tester.view.physicalSize = const Size(1000, 4000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        int removePaths = 0;
        int unmountPaths = 0;

        for (int it = 0; it < _iterations; it++) {
          final bool removeRow = it.isEven;
          if (removeRow) {
            removePaths++;
          } else {
            unmountPaths++;
          }
          final int n = rowCount(random, 10).value;
          final List<String> urls = <String>[
            for (int r = 0; r < n; r++) _rowUrl(r, kind(random, 10).value),
          ];
          final int edited = pick(random, 10).value % n;
          final String pending = 'https://example.com/pending$it.png';
          final int elapsed = elapsedMs(random, 10).value;
          final int after = afterMs(random, 10).value;
          final String ctx =
              'iteration $it, removeRow=$removeRow, urls=$urls, '
              'edited=$edited, elapsed=$elapsed, after=$after';

          final RecordingImageProviderFactory factory =
              RecordingImageProviderFactory(
                (String url) => url.contains('/fail')
                    ? FailingImageProvider()
                    : NeverCompletingImageProvider(),
              );

          await tester.pumpWidget(
            MaterialApp(
              home: BlocProvider<AdminProductsCubit>.value(
                value: cubit,
                child: AdminProductFormScreen(
                  product: _product(urls),
                  onDone: () {},
                  imageProviderFactory: factory.call,
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump();

          expect(_previews, findsNWidgets(n), reason: ctx);

          await tester.enterText(_urlFields.at(edited), pending);
          await tester.pump(Duration(milliseconds: elapsed));

          if (removeRow) {
            await tester.tap(find.byTooltip('Remove URL').at(edited));
            await tester.pump();
            expect(_previews, findsNWidgets(n - 1), reason: ctx);
          } else {
            await tester.pumpWidget(const SizedBox());
          }

          await tester.pump(Duration(milliseconds: after));
          await tester.pump(const Duration(milliseconds: 600));

          expect(factory.requested, isNot(contains(pending)), reason: ctx);
          expect(tester.takeException(), isNull, reason: ctx);

          if (removeRow) {
            await tester.pumpWidget(const SizedBox());
          }
        }

        expect(removePaths, greaterThan(0));
        expect(unmountPaths, greaterThan(0));
      },
    );
  });

  group('Property 6', () {
    // Feature: product-image-url-preview, Property 6: Row removal preserves preview-to-controller binding
    // Validates: Requirements 6.1, 6.2, 6.3

    testWidgets(
      'removing a row keeps each remaining preview bound to its own controller',
      (WidgetTester tester) async {
        final Random random = Random(6);
        final Generator<int> rowCount = any.choose(const <int>[2, 3, 4, 5, 6]);
        final Generator<int> kind = any.choose(const <int>[0, 1, 2, 3]);
        final Generator<int> pick = any.choose(
          List<int>.generate(60, (int i) => i),
        );

        tester.view.physicalSize = const Size(1000, 4000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        for (int it = 0; it < _iterations; it++) {
          final int n = rowCount(random, 10).value;
          final List<String> urls = <String>[
            for (int r = 0; r < n; r++) _rowUrl(r, kind(random, 10).value),
          ];
          final int removed = pick(random, 10).value % n;
          final String ctx = 'iteration $it, urls=$urls, removed=$removed';

          final RecordingImageProviderFactory factory =
              RecordingImageProviderFactory(
                (String url) => url.contains('/fail')
                    ? FailingImageProvider()
                    : NeverCompletingImageProvider(),
              );

          await tester.pumpWidget(
            MaterialApp(
              home: BlocProvider<AdminProductsCubit>.value(
                value: cubit,
                child: AdminProductFormScreen(
                  product: _product(urls),
                  onDone: () {},
                  imageProviderFactory: factory.call,
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump();

          expect(_previews, findsNWidgets(n), reason: ctx);

          final List<String> before = <String>[
            for (int r = 0; r < n; r++) _snapshot(r),
          ];
          final int callsBefore = factory.requested.length;

          await tester.tap(find.byTooltip('Remove URL').at(removed));
          await tester.pump();

          expect(_previews, findsNWidgets(n - 1), reason: ctx);

          final List<String> expected = <String>[
            for (int r = 0; r < n; r++)
              if (r != removed) before[r],
          ];
          final List<String> remainingUrls = <String>[
            for (int r = 0; r < n; r++)
              if (r != removed) urls[r],
          ];

          // Check immediately, mid-debounce and beyond the debounce.
          for (final int ms in const <int>[0, 300, 400, 600]) {
            if (ms > 0) await tester.pump(Duration(milliseconds: ms));
            for (int i = 0; i < n - 1; i++) {
              expect(_snapshot(i), expected[i], reason: '$ctx, row $i');
              expect(
                tester.widget<TextField>(_urlFields.at(i)).controller?.text,
                remainingUrls[i],
                reason: '$ctx, row $i controller',
              );
            }
            expect(factory.requested.length, callsBefore, reason: ctx);
          }

          await tester.pumpWidget(const SizedBox());
        }
      },
    );
  });

  group('Property 8', () {
    // Feature: product-image-url-preview, Property 8: One preview per row
    // Validates: Requirements 1.1, 1.2

    testWidgets(
      'form renders exactly one preview per URL row, left of its text field',
      (WidgetTester tester) async {
        final Random random = Random(8);
        final Generator<int> rowCount = any.choose(const <int>[
          1,
          2,
          3,
          4,
          5,
          6,
        ]);
        final Generator<int> kind = any.choose(const <int>[0, 1, 2, 3]);

        tester.view.physicalSize = const Size(1000, 4000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        int editPaths = 0;
        int addPaths = 0;

        for (int it = 0; it < _iterations; it++) {
          final bool editMode = it.isEven;
          if (editMode) {
            editPaths++;
          } else {
            addPaths++;
          }
          final int n = rowCount(random, 10).value;
          final List<String> urls = <String>[
            for (int r = 0; r < n; r++) _rowUrl(r, kind(random, 10).value),
          ];
          final String ctx =
              'iteration $it, editMode=$editMode, n=$n, '
              'urls=$urls';

          final RecordingImageProviderFactory factory =
              RecordingImageProviderFactory(
                (String url) => url.contains('/fail')
                    ? FailingImageProvider()
                    : NeverCompletingImageProvider(),
              );

          await tester.pumpWidget(
            MaterialApp(
              home: BlocProvider<AdminProductsCubit>.value(
                value: cubit,
                child: AdminProductFormScreen(
                  product: editMode ? _product(urls) : null,
                  onDone: () {},
                  imageProviderFactory: factory.call,
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump();

          if (!editMode) {
            for (int i = 1; i < n; i++) {
              await tester.tap(find.text('Add image URL'));
              await tester.pump();
            }
          }

          expect(_previews, findsNWidgets(n), reason: ctx);
          expect(_urlFields, findsNWidgets(n), reason: ctx);

          for (int i = 0; i < n; i++) {
            final Offset preview = tester.getTopLeft(_previews.at(i));
            final Offset field = tester.getTopLeft(_urlFields.at(i));
            expect(preview.dx, lessThan(field.dx), reason: '$ctx, row $i dx');
            // Same row: vertical ranges overlap.
            final Rect pr = tester.getRect(_previews.at(i));
            final Rect fr = tester.getRect(_urlFields.at(i));
            expect(
              pr.top < fr.bottom && fr.top < pr.bottom,
              isTrue,
              reason: '$ctx, row $i same row',
            );
          }

          await tester.pumpWidget(const SizedBox());
        }

        expect(editPaths, greaterThan(0));
        expect(addPaths, greaterThan(0));
      },
    );
  });
}
