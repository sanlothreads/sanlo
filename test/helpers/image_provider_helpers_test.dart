import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'image_provider_helpers.dart';

Widget _host(ImageProvider p) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Image(
      image: p,
      frameBuilder: (c, child, frame, sync) =>
          (frame == null && !sync) ? const Text('loading') : const Text('ok'),
      errorBuilder: (c, e, s) => const Text('error'),
    ),
  );
}

void main() {
  testWidgets('succeeding provider loads', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(_host(succeedingImageProvider()));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(find.text('ok'), findsOneWidget);
  });

  testWidgets('never-completing provider stays loading', (tester) async {
    await tester.pumpWidget(_host(NeverCompletingImageProvider()));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('loading'), findsOneWidget);
  });

  testWidgets('failing provider triggers errorBuilder', (tester) async {
    await tester.pumpWidget(_host(FailingImageProvider()));
    await tester.pump();
    await tester.pump();
    expect(find.text('error'), findsOneWidget);
  });

  test('recording factory stores urls and counts calls', () {
    final RecordingImageProviderFactory f = RecordingImageProviderFactory();
    f('https://a.com/1.png');
    f('https://b.com/2.png');
    expect(f.callCount, 2);
    expect(f.requested, <String>['https://a.com/1.png', 'https://b.com/2.png']);
  });
}
