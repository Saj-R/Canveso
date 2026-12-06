import 'dart:ui';
import 'package:flutter/material.dart';

const studioInk = Color(0xff090e4d),
    studioBlue = Color(0xffbfdefc),
    studioCream = Color(0xfffff7eb);

class StudioButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final bool selected;
  final Color color;
  const StudioButton({
    super.key,
    required this.child,
    this.onPressed,
    this.selected = false,
    this.color = studioCream,
  });
  @override
  State<StudioButton> createState() => _StudioButtonState();
}

class _StudioButtonState extends State<StudioButton> {
  bool down = false;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.onPressed != null,
    child: GestureDetector(
      onTapDown:
          widget.onPressed == null ? null : (_) => setState(() => down = true),
      onTapCancel: () => setState(() => down = false),
      onTapUp: (_) => setState(() => down = false),
      onTap: widget.onPressed,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 100),
        scale: down ? .96 : 1,
        child: StudioGlassSurface(
          tint: widget.selected ? Colors.yellow : widget.color,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: DefaultTextStyle.merge(
              style: const TextStyle(
                color: studioInk,
                fontWeight: FontWeight.w800,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Frosted control surface matching the native editor's translucent controls.
/// Canvas and artwork cards remain opaque; only controls use this treatment.
class StudioGlassSurface extends StatelessWidget {
  final Widget child;
  final Color tint;
  final double radius;
  const StudioGlassSurface({
    super.key,
    required this.child,
    this.tint = studioCream,
    this.radius = 21,
  });
  @override
  Widget build(BuildContext context) {
    final solid =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.highContrastOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: solid ? 0 : 12,
          sigmaY: solid ? 0 : 12,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(
                  tint.withValues(alpha: .24),
                  Colors.white.withValues(alpha: solid ? 1 : .78),
                ),
                tint.withValues(alpha: solid ? 1 : .66),
              ],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: .85)),
          ),
          child: child,
        ),
      ),
    );
  }
}

class StudioPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final bool glass;
  const StudioPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(10),
    this.glass = false,
  });
  @override
  Widget build(BuildContext context) =>
      glass
          ? StudioGlassSurface(child: Padding(padding: padding, child: child))
          : Container(
            padding: padding,
            decoration: BoxDecoration(
              color: studioCream,
              borderRadius: BorderRadius.circular(22),
            ),
            child: child,
          );
}

class StudioMembershipBadge extends StatelessWidget {
  final VoidCallback onPressed;
  const StudioMembershipBadge({super.key, required this.onPressed});
  @override
  Widget build(BuildContext context) => StudioButton(
    selected: true,
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/PayCuteStar.png', width: 22, height: 22),
        const SizedBox(width: 4),
        const Text('Free', maxLines: 1, style: TextStyle(fontSize: 12)),
      ],
    ),
  );
}
