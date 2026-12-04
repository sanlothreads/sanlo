import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sanlo/features/admin/domain/entities/admin_product.dart';
import 'package:sanlo/features/admin/presentation/cubit/admin_products_cubit.dart';
import 'package:sanlo/features/admin/presentation/cubit/admin_products_state.dart';
import 'package:sanlo/features/admin/presentation/screens/admin_product_form_screen.dart';
import 'package:sanlo/features/admin/presentation/widgets/image_url_preview.dart';
import 'package:sanlo/features/catalog/domain/entities/category.dart';

import '../../../../helpers/image_provider_helpers.dart';

class MockAdminProductsCubit extends MockCubit<AdminProductsState>
    implements AdminProductsCubit {}

class FakeAdminProduct extends Fake implements AdminProduct {}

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

Finder _inPreview(int i, IconData icon) =>
    find.descendant(of: _previews.at(i), matching: find.byIcon(icon));

void main() {
  late MockAdminProductsCubit cubit;

  setUpAll(() => registerFallbackValue(FakeAdminProduct()));

  setUp(() {
    cubit = MockAdminProductsCubit();
    when(() => cubit.saveProduct(any())).thenAnswer((_) async {});
  });

  Future<void> pumpForm(
    WidgetTester tester, {
    AdminProduct? product,
    required RecordingImageProviderFactory factory,
    VoidCallback? onDone,
  }) async {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<AdminProductsCubit>.value(
          value: cubit,
          child: AdminProductFormScreen(
            product: product,
            onDone: onDone ?? () {},
            imageProviderFactory: factory.call,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('add mode shows one preview in Placeholder state', (
    tester,
  ) async {
    final factory = RecordingImageProviderFactory();
    await pumpForm(tester, factory: factory);

    expect(_previews, findsOneWidget);
    expect(_inPreview(0, Icons.image_outlined), findsOneWidget);
    expect(factory.callCount, 0);
  });

  testWidgets('Add image URL appends a Placeholder preview', (tester) async {
    final factory = RecordingImageProviderFactory();
    await pumpForm(tester, factory: factory);

    await tester.tap(find.text('Add image URL'));
    await tester.pump();

    expect(_previews, findsNWidgets(2));
    expect(_urlFields, findsNWidgets(2));
    expect(_inPreview(1, Icons.image_outlined), findsOneWidget);
  });

  testWidgets('preview is to the left of its URL field', (tester) async {
    final factory = RecordingImageProviderFactory();
    await pumpForm(tester, factory: factory);
    await tester.tap(find.text('Add image URL'));
    await tester.pump();

    for (int i = 0; i < 2; i++) {
      final double previewX = tester.getTopLeft(_previews.at(i)).dx;
      final double fieldX = tester.getTopLeft(_urlFields.at(i)).dx;
      expect(previewX, lessThan(fieldX));
    }
  });

  testWidgets('edit mode: valid fetches once, invalid errors, empty shows '
      'placeholder', (tester) async {
    final factory = RecordingImageProviderFactory();
    await pumpForm(
      tester,
      factory: factory,
      product: _product(<String>['https://a.com/1.png', 'not a url', '']),
    );
    await tester.pump();

    expect(_previews, findsNWidgets(3));
    expect(factory.requested, <String>['https://a.com/1.png']);
    expect(
      find.byKey(const ValueKey<String>('https://a.com/1.png')),
      findsOneWidget,
    );
    expect(_inPreview(1, Icons.broken_image_outlined), findsOneWidget);
    expect(_inPreview(2, Icons.image_outlined), findsOneWidget);
  });

  testWidgets('removing first of three rows keeps previews bound and does not '
      'refetch', (tester) async {
    final factory = RecordingImageProviderFactory();
    const List<String> urls = <String>[
      'https://a.com/1.png',
      'https://a.com/2.png',
      'https://a.com/3.png',
    ];
    await pumpForm(tester, factory: factory, product: _product(urls));
    await tester.pump();
    expect(factory.callCount, 3);

    await tester.tap(find.byTooltip('Remove URL').first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(_previews, findsNWidgets(2));
    expect(find.byKey(ValueKey<String>(urls[0])), findsNothing);
    expect(find.byKey(ValueKey<String>(urls[1])), findsOneWidget);
    expect(find.byKey(ValueKey<String>(urls[2])), findsOneWidget);
    expect(
      find.descendant(
        of: _previews.at(0),
        matching: find.byKey(ValueKey<String>(urls[1])),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _previews.at(1),
        matching: find.byKey(ValueKey<String>(urls[2])),
      ),
      findsOneWidget,
    );
    expect(factory.callCount, 3);
  });

  testWidgets('submitting an empty URL field shows Enter image URL', (
    tester,
  ) async {
    final factory = RecordingImageProviderFactory();
    await pumpForm(tester, factory: factory);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Add product'));
    await tester.pump();

    expect(find.text('Enter image URL'), findsOneWidget);
    verifyNever(() => cubit.saveProduct(any()));
  });

  testWidgets('saving with failing previews still saves trimmed URLs with no '
      'dialog', (tester) async {
    final factory = RecordingImageProviderFactory(
      (_) => FailingImageProvider(),
    );
    bool done = false;
    await pumpForm(
      tester,
      factory: factory,
      product: _product(<String>['https://a.com/1.png', 'https://a.com/2.png']),
      onDone: () => done = true,
    );
    await tester.pump();
    expect(_inPreview(0, Icons.broken_image_outlined), findsOneWidget);

    await tester.enterText(_urlFields.at(0), '  https://a.com/x.png  ');
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('Save changes'));
    await tester.pump();
    await tester.pump();

    final AdminProduct saved =
        verify(() => cubit.saveProduct(captureAny())).captured.single
            as AdminProduct;
    expect(saved.imageUrls, <String>[
      'https://a.com/x.png',
      'https://a.com/2.png',
    ]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    expect(done, isTrue);
  });
}
