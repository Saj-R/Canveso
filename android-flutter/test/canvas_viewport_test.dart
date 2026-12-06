import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/paint/canvas_viewport.dart';

void main() {
  testWidgets(
    'two fingers rotate/zoom sheet; a stationary two-finger tap undoes once',
    (tester) async {
      final controller = TransformationController();
      var undos = 0, cancels = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 400,
              height: 400,
              child: CanvasViewport(
                controller: controller,
                onUndo: () => undos++,
                onMultitouch: () => cancels++,
                child: const ColoredBox(color: Colors.white),
              ),
            ),
          ),
        ),
      );
      final center = tester.getCenter(find.byType(CanvasViewport));
      final a = await tester.startGesture(
        center - const Offset(50, 0),
        pointer: 1,
      );
      final b = await tester.startGesture(
        center + const Offset(50, 0),
        pointer: 2,
      );
      await a.up();
      await b.up();
      expect(undos, 1);
      expect(cancels, 1);
      final c = await tester.startGesture(
        center - const Offset(50, 0),
        pointer: 3,
      );
      final d = await tester.startGesture(
        center + const Offset(50, 0),
        pointer: 4,
      );
      await d.moveTo(center + const Offset(90, 60));
      await c.up();
      await d.up();
      expect(controller.value.getMaxScaleOnAxis(), greaterThan(1));
      expect(controller.value.entry(0, 1).abs(), greaterThan(.1));
      expect(undos, 1);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
}
