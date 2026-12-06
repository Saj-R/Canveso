import 'package:flutter/material.dart';

class StudioColorPicker extends StatefulWidget {
  const StudioColorPicker({
    super.key,
    required this.color,
    required this.onChanged,
  });
  final Color color;
  final ValueChanged<Color> onChanged;
  @override
  State<StudioColorPicker> createState() => _StudioColorPickerState();
}

class _StudioColorPickerState extends State<StudioColorPicker> {
  late Color selected = widget.color;
  int tab = 0;
  void choose(Color value) {
    setState(() => selected = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Icon(Icons.colorize, color: Colors.blue),
            const Spacer(),
            const Text(
              'Color',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Grid')),
            ButtonSegment(value: 1, label: Text('Spectrum')),
            ButtonSegment(value: 2, label: Text('Sliders')),
          ],
          selected: {tab},
          onSelectionChanged: (v) => setState(() => tab = v.first),
        ),
        const SizedBox(height: 16),
        if (tab == 0)
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 1.2,
              child: LayoutBuilder(
                builder:
                    (context, box) => Column(
                      children: List.generate(
                        10,
                        (row) => Expanded(
                          child: Row(
                            children: List.generate(12, (col) {
                              final color =
                                  row == 0
                                      ? Color.lerp(
                                        Colors.white,
                                        Colors.black,
                                        col / 11,
                                      )!
                                      : HSVColor.fromAHSV(
                                        1,
                                        (190 + col * 30) % 360,
                                        row < 6 ? 1 : (10 - row) / 5,
                                        row < 6 ? .2 + row * .16 : 1,
                                      ).toColor();
                              return Expanded(
                                child: GestureDetector(
                                  onTap: () => choose(color),
                                  child: ColoredBox(
                                    color: color,
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                    ),
              ),
            ),
          ),
        if (tab == 1)
          AspectRatio(
            aspectRatio: 1.2,
            child: LayoutBuilder(
              builder:
                  (context, box) => GestureDetector(
                    onPanDown: (d) => spectrum(d.localPosition, box.biggest),
                    onPanUpdate: (d) => spectrum(d.localPosition, box.biggest),
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.red,
                            Colors.yellow,
                            Colors.green,
                            Colors.cyan,
                            Colors.blue,
                            Colors.purple,
                            Colors.red,
                          ],
                        ),
                      ),
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white,
                              Colors.transparent,
                              Colors.black,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
            ),
          ),
        if (tab == 2)
          for (var channel = 0; channel < 3; channel++)
            Row(
              children: [
                Text(['Red', 'Green', 'Blue'][channel]),
                Expanded(
                  child: Slider(
                    value: [selected.r, selected.g, selected.b][channel],
                    onChanged: (v) {
                      final rgb = [selected.r, selected.g, selected.b];
                      rgb[channel] = v;
                      choose(
                        Color.from(
                          alpha: 1,
                          red: rgb[0],
                          green: rgb[1],
                          blue: rgb[2],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
        const SizedBox(height: 18),
        Row(
          children: [
            Container(
              width: 64,
              height: 54,
              decoration: BoxDecoration(
                color: selected,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            const SizedBox(width: 16),
            Text(
              '#${selected.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
            ),
          ],
        ),
      ],
    ),
  );
  void spectrum(Offset point, Size size) {
    final x = (point.dx / size.width).clamp(0.0, 1.0),
        y = (point.dy / size.height).clamp(0.0, 1.0);
    choose(
      HSVColor.fromAHSV(
        1,
        x * 360,
        y < .5 ? y * 2 : 1,
        y < .5 ? 1 : (1 - y) * 2,
      ).toColor(),
    );
  }
}
