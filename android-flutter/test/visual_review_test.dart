import 'package:canveso/screens/payments.dart';
import 'package:canveso/editor.dart';
import 'package:canveso/domain/artwork.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final entry
      in {
        'phone': const Size(390, 844),
        'tablet': const Size(1280, 800),
      }.entries) {
    testWidgets('capture ${entry.key}', (tester) async {
      tester.view.physicalSize = entry.value;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => '/tmp/canveso-visual',
          );
      await tester.runAsync(
        () => rootBundle.loadString('assets/template_catalog.json'),
      );
      final key = GlobalKey();
      await tester.runAsync(() async {
        final loader = FontLoader('CanvesoRounded');
        for (final weight in [400, 600, 700, 800]) {
          loader.addFont(
            File(
              'assets/fonts/Nunito-$weight.ttf',
            ).readAsBytes().then((b) => ByteData.sublistView(b)),
          );
        }
        await loader.load();
      });
      await tester.runAsync(() async {
        final loader = FontLoader('MaterialIcons')..addFont(
          File(
            '/Users/sajaalramlawi/development/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytes().then((b) => ByteData.sublistView(b)),
        );
        await loader.load();
      });
      await tester.pumpWidget(
        RepaintBoundary(key: key, child: const CanvesoApp()),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        for (var i = 0; i < 12; i++) {
          await precacheImage(
            AssetImage('assets/catalog/cover_$i.png'),
            tester.element(find.byType(StudioHome)),
          );
          await precacheImage(
            AssetImage('assets/catalog/icon_$i.png'),
            tester.element(find.byType(StudioHome)),
          );
        }
        for (final id in [
          'pencil',
          'crayon',
          'watercolor',
          'oil',
          'pastel',
          'spray',
        ]) {
          await precacheImage(
            AssetImage('assets/catalog/brush_$id.png'),
            tester.element(find.byType(StudioHome)),
          );
        }
      });
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      });
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory('verification').create(recursive: true);
        await File(
          'verification/${entry.key}-home.png',
        ).writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: ThemeData(fontFamily: 'CanvesoRounded'),
            home: DrawingEditor(
              artwork: Artwork(
                id: 'visual',
                title: 'Mountain Lake',
                templateId: 0,
                width: 1600,
                height: 1132,
                strokes: [
                  {
                    'color': Colors.blue.toARGB32(),
                    'size': 12.0,
                    'points': [
                      [.15, .2],
                      [.25, .4],
                      [.6, .5],
                    ],
                  },
                ],
              ),
              store: ArtworkStore(Directory('/tmp/canveso-visual')),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      });
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          'verification/${entry.key}-editor.png',
        ).writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 150));
      for (final coins in [false, true]) {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(fontFamily: 'CanvesoRounded'),
              home: PaymentScreen(key: ValueKey(coins), coins: coins),
            ),
          ),
        );
        await tester.runAsync(() async {
          for (final asset in [
            'PayPlusLogo',
            'PaySky',
            'PayCoin',
            'PayMonthly',
            'PayYearly',
            'PayBook',
            'PayPrinter',
            'PayStack',
            'PayPack10',
            'PayPack25',
            'PayPack55',
          ]) {
            await precacheImage(
              AssetImage('assets/$asset.png'),
              tester.element(find.byType(PaymentScreen)),
            );
          }
        });
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            'verification/${entry.key}-${coins ? 'coins' : 'plans'}.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  }
}
