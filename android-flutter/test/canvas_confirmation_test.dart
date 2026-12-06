import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/screens/canvas_size_dialog.dart';
import 'package:canveso/domain/page_sizes.dart';

void main() {
  for (final entry
      in {
        'phone': const Size(390, 844),
        'tablet': const Size(1280, 800),
      }.entries) {
    testWidgets(
      'canvas confirmation visible and selects preset on ${entry.key}',
      (tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(() async {
          final loader = FontLoader('Nunito')..addFont(
            File(
              'assets/fonts/Nunito-400.ttf',
            ).readAsBytes().then(ByteData.sublistView),
          );
          await loader.load();
          final icons = FontLoader('MaterialIcons')..addFont(
            File(
              '/Users/sajaalramlawi/development/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
            ).readAsBytes().then(ByteData.sublistView),
          );
          await icons.load();
        });
        CanvasSize? chosen;
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              theme: ThemeData(fontFamily: 'Nunito'),
              home: Builder(
                builder:
                    (context) => Scaffold(
                      body: TextButton(
                        onPressed: () async {
                          chosen = await chooseCanvasSize(context);
                        },
                        child: const Text('Open'),
                      ),
                    ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final check = find.byTooltip('Create Canvas');
        expect(check, findsOneWidget);
        expect(
          tester.getCenter(check).dy,
          lessThan(tester.getCenter(find.text('A4 Portrait')).dy),
        );
        await tester.tap(find.text('A4 Landscape'));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            'verification/${entry.key}-canvas-dialog.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
        await tester.tap(check);
        await tester.pumpAndSettle();
        expect(chosen?.width, 1600);
        expect(chosen?.height, 1132);
      },
    );
  }
}
