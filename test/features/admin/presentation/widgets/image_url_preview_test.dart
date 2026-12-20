import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanlo/features/admin/presentation/widgets/image_url_preview.dart';

import '../../../../helpers/image_provider_helpers.dart';

const String _url = 'https://example.com/a.png';
const String _url2 = 'https://example.com/b.png';

Finder get _placeholder => find.byIcon(Icons.image_outlined);
Finder get _errorIcon => find.byIcon(Icons.broken_image_outlined);
Finder get _spinner => find.byType(CircularProgressIndicator);

Widget _host(
  TextEditingController controller,
  RecordingImageProviderFactory factory,
) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: ImageUrlPreview(
        controller: controller,
        imageProviderFactory: factory.call,
      ),
    ),
  ),
);

void main() {
  late TextEditingController controller;

  setUp(() => controller = TextEditingController());
  tearDown(() => controller.dispose());

  const Duration ms499 = Duration(milliseconds: 499);
  const Duration ms1 = Duration(milliseconds: 1);

  testWidgets('shows Placeholder on empty text', (tester) async {
    final factory = RecordingImageProviderFactory();
    await tester.pumpWidget(_host(controller, factory));
    expect(_placeholder, findsOneWidget);
    expect(_spinner, findsNothing);
    expect(factory.callCount, 0);
  });

  testWidgets('size is within 48..56 and square', (tester) async {
    final factory = RecordingImageProviderFactory();
    await tester.pumpWidget(_host(controller, factory));
    final Size size = tester.getSize(find.byType(ImageUrlPreview));
    expect(size.width, inInclusiveRange(48, 56));
    expect(size.width, size.height);
  });

  testWidgets('shows Loading with a never-completing provider', (tester) async {
    final factory = RecordingImageProviderFactory(
      (_) => NeverCompletingImageProvider(),
    );
    controller.text = _url;
    await tester.pumpWidget(_host(controller, factory));
    await tester.pump();
    expect(_spinner, findsOneWidget);
    expect(factory.callCount, 1);
  });

  testWidgets('shows Loaded with BoxFit.cover for a succeeding provider', (
    tester,
  ) async {
    final factory = RecordingImageProviderFactory();
    controller.text = _url;
    await tester.pumpWidget(_host(controller, factory));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    await tester.pump();
    expect(_spinner, findsNothing);
    expect(_errorIcon, findsNothing);
    final Image image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.cover);
  });

  testWidgets('shows Error for a failing provider', (tester) async {
    final factory = RecordingImageProviderFactory(
      (_) => FailingImageProvider(),
    );
    controller.text = _url;
    await tester.pumpWidget(_host(controller, factory));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    await tester.pump();
    expect(_errorIcon, findsOneWidget);
    expect(_spinner, findsNothing);
  });

  testWidgets('shows Error for an invalid URL without calling the factory', (
    tester,
  ) async {
    final factory = RecordingImageProviderFactory();
    controller.text = 'ftp://example.com/a.png';
    await tester.pumpWidget(_host(controller, factory));
    expect(_errorIcon, findsOneWidget);
    expect(factory.callCount, 0);

    controller.text = 'not a url';
    await tester.pump(const Duration(milliseconds: 500));
    expect(_errorIcon, findsOneWidget);
    expect(factory.callCount, 0);
  });

  testWidgets('returns to Placeholder when text is cleared', (tester) async {
    final factory = RecordingImageProviderFactory(
      (_) => NeverCompletingImageProvider(),
    );
    controller.text = _url;
    await tester.pumpWidget(_host(controller, factory));
    await tester.pump();
    expect(_spinner, findsOneWidget);

    controller.clear();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_placeholder, findsOneWidget);
    expect(_spinner, findsNothing);
  });

  group('debounce', () {
    testWidgets('commits at 500 ms, not at 499 ms', (tester) async {
      final factory = RecordingImageProviderFactory(
        (_) => NeverCompletingImageProvider(),
      );
      await tester.pumpWidget(_host(controller, factory));
      controller.text = _url;
      await tester.pump(ms499);
      expect(_placeholder, findsOneWidget);
      expect(factory.callCount, 0);

      await tester.pump(ms1);
      expect(_spinner, findsOneWidget);
      expect(factory.requested, <String>[_url]);
    });

    testWidgets('second edit at 400 ms restarts the timer (commit at 900 ms)', (
      tester,
    ) async {
      final factory = RecordingImageProviderFactory(
        (_) => NeverCompletingImageProvider(),
      );
      await tester.pumpWidget(_host(controller, factory));
      controller.text = _url;
      await tester.pump(const Duration(milliseconds: 400));
      controller.text = _url2;

      await tester.pump(const Duration(milliseconds: 499)); // t = 899
      expect(factory.callCount, 0);
      expect(_placeholder, findsOneWidget);

      await tester.pump(ms1); // t = 900
      expect(factory.requested, <String>[_url2]);
      expect(_spinner, findsOneWidget);
    });
  });

  testWidgets('dispose cancels a pending timer', (tester) async {
    final factory = RecordingImageProviderFactory();
    await tester.pumpWidget(_host(controller, factory));
    controller.text = _url;
    await tester.pump(const Duration(milliseconds: 100));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(factory.callCount, 0);
  });

  testWidgets('controller swap re-subscribes and re-evaluates', (tester) async {
    final factory = RecordingImageProviderFactory(
      (_) => NeverCompletingImageProvider(),
    );
    final TextEditingController other = TextEditingController(text: _url2);
    addTearDown(other.dispose);

    await tester.pumpWidget(_host(controller, factory));
    expect(_placeholder, findsOneWidget);

    await tester.pumpWidget(_host(other, factory));
    await tester.pump();
    expect(factory.requested, <String>[_url2]);
    expect(_spinner, findsOneWidget);

    // Old controller no longer drives the preview.
    controller.text = _url;
    await tester.pump(const Duration(seconds: 1));
    expect(factory.requested, <String>[_url2]);

    // New controller does.
    other.clear();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_placeholder, findsOneWidget);
  });

  testWidgets('pre-filled valid text fetches immediately without debounce', (
    tester,
  ) async {
    final factory = RecordingImageProviderFactory(
      (_) => NeverCompletingImageProvider(),
    );
    controller.text = _url;
    await tester.pumpWidget(_host(controller, factory));
    expect(factory.requested, <String>[_url]);
    await tester.pump();
    expect(_spinner, findsOneWidget);
  });
}
