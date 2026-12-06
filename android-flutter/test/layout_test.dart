import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:canveso/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => '/tmp/canveso-flutter-widget-test',
        );
  });
  for (final size in [
    const Size(390, 844),
    const Size(844, 390),
    const Size(600, 960),
    const Size(800, 1280),
    const Size(1280, 800),
    const Size(1024, 1366),
  ]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('Library fits $size at $scale', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(
          () => rootBundle.loadString('assets/template_catalog.json'),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(scale),
              ),
              child: const StudioHome(),
            ),
          ),
        );
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 150));
        });
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Mountain Lake'), findsOneWidget);
      });
    }
  }
}
