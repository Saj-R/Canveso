import 'package:flutter/material.dart';

/// Pre-rendered with the canvas engine, so scrolling never renders paint.
class BrushPresetCard extends StatelessWidget {
  final String name, material;
  final int catalogIndex;
  final bool selected;
  final bool compact;
  final Color previewColor;
  final VoidCallback onTap;
  const BrushPresetCard({
    super.key,
    required this.name,
    required this.material,
    required this.catalogIndex,
    required this.selected,
    required this.onTap,
    this.compact = false,
    this.previewColor = const Color(0xffd75094),
  });

  // White paper stays white; pigment density/texture carries the chosen hue.
  ColorFilter get pigmentTint {
    final hsv = HSVColor.fromColor(previewColor);
    final visibleColor = hsv.withValue(hsv.value.clamp(0, .72)).toColor();
    final r = visibleColor.r, g = visibleColor.g, b = visibleColor.b;
    return ColorFilter.matrix([
      (1 - r) * .2126,
      (1 - r) * .7152,
      (1 - r) * .0722,
      0,
      r * 255,
      (1 - g) * .2126,
      (1 - g) * .7152,
      (1 - g) * .0722,
      0,
      g * 255,
      (1 - b) * .2126,
      (1 - b) * .7152,
      (1 - b) * .0722,
      0,
      b * 255,
      0,
      0,
      0,
      1,
      0,
    ]);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: selected ? const Color(0xfffff3fb) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? const Color(0xffaa65ce) : const Color(0xffeee8e2),
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xff101344),
                      ),
                    ),
                  ),
                  if (selected)
                    const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.check_circle,
                        size: 17,
                        color: Color(0xff9956bf),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              ColorFiltered(
                colorFilter: pigmentTint,
                child: Image.asset(
                  'assets/brush_previews/preview_$catalogIndex.png',
                  width: double.infinity,
                  height: compact ? 40 : 68,
                  fit: BoxFit.contain,
                  semanticLabel: '$name paint texture sample',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
