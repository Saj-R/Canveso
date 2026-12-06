import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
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
  testWidgets('Library loads its original catalog', (tester) async {
    await tester.pumpWidget(const CanvesoApp());
    await tester.pumpAndSettle();
    expect(find.text('Mountain Lake'), findsOneWidget);
    expect(find.text('Flower Fox'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
