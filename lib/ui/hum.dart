import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'hum_palette.dart';

/// Full-screen cream paper with fine grain and pale fibres. Every route sits
/// on this ground, so no screen paints a flat grey background of its own.
class HumBackdrop extends StatelessWidget {
  final Widget child;

  const HumBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return ColoredBox(
      color: palette.paper,
      child: CustomPaint(
        painter: _PaperGrainPainter(
          seed: 7,
          intensity: 0.85,
          dark: false,
          palette: palette,
        ),
        child: child,
      ),
    );
  }
}

/// A sheet of Hum paper: solid tinted colour with deterministic grain and
/// fibres painted over it. The colour is always a token from [HumPalette].
class PaperSurface extends StatelessWidget {
  final Widget? child;
  final Color color;
  final BorderRadius? borderRadius;
  final double grain;
  final int seed;

  const PaperSurface({
    super.key,
    this.child,
    required this.color,
    this.borderRadius,
    this.grain = 1,
    this.seed = 11,
  });

  @override
  Widget build(BuildContext context) {
    final dark = color.computeLuminance() < 0.35;
    final painted = CustomPaint(
      painter: _PaperGrainPainter(
        seed: seed,
        intensity: grain,
        dark: dark,
        palette: context.hum,
      ),
      child: ColoredBox(color: color, child: child ?? const SizedBox.expand()),
    );
    final radius = borderRadius ?? BorderRadius.zero;
    return ClipRRect(borderRadius: radius, child: painted);
  }
}

class _PaperGrainPainter extends CustomPainter {
  final int seed;
  final double intensity;
  final bool dark;
  final HumPalette palette;

  const _PaperGrainPainter({
    required this.seed,
    required this.intensity,
    required this.dark,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rng = math.Random(seed);
    final area = size.width * size.height;

    final speckCount = ((area / 1600) * intensity).clamp(14.0, 220.0).round();
    final speckPaint = Paint()
      ..color = dark ? palette.paper.withAlpha(18) : palette.ink.withAlpha(11);
    for (var i = 0; i < speckCount; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      final radius = 0.35 + rng.nextDouble() * 0.9;
      canvas.drawCircle(Offset(x, y), radius, speckPaint);
    }

    final fibreCount = ((area / 8500) * intensity).clamp(4.0, 30.0).round();
    final fibrePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.8
      ..color = dark
          ? palette.paper.withAlpha(16)
          : palette.fringe.withAlpha(165);
    for (var i = 0; i < fibreCount; i++) {
      final start = Offset(
        rng.nextDouble() * size.width,
        rng.nextDouble() * size.height,
      );
      final length = 3.0 + rng.nextDouble() * 10.0;
      final angle = rng.nextDouble() * math.pi;
      final end = Offset(
        start.dx + math.cos(angle) * length,
        start.dy + math.sin(angle) * length * 0.45,
      );
      canvas.drawLine(start, end, fibrePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _PaperGrainPainter oldDelegate) {
    return oldDelegate.seed != seed ||
        oldDelegate.intensity != intensity ||
        oldDelegate.dark != dark ||
        oldDelegate.palette.paper != palette.paper ||
        oldDelegate.palette.ink != palette.ink ||
        oldDelegate.palette.fringe != palette.fringe;
  }
}

/// Jagged torn-paper edge. Deterministic for a given [seed], applied to top
/// and/or bottom edges; sides stay straight so screens align cleanly.
class TornEdgeClipper extends CustomClipper<Path> {
  final bool top;
  final bool bottom;
  final int seed;
  final double amplitude;
  final double tooth;

  const TornEdgeClipper({
    this.top = false,
    this.bottom = false,
    this.seed = 3,
    this.amplitude = 7,
    this.tooth = 16,
  });

  @override
  Path getClip(Size size) {
    final rng = math.Random(seed);
    double edgeY() => amplitude * (0.25 + 0.75 * rng.nextDouble());

    final path = Path();
    final firstTop = top ? edgeY() : 0.0;
    path.moveTo(0, firstTop);

    if (top) {
      var x = 0.0;
      while (x < size.width) {
        final step = tooth * (0.55 + rng.nextDouble() * 0.7);
        x = math.min(size.width, x + step);
        path.lineTo(x, edgeY());
      }
    } else {
      path.lineTo(size.width, 0);
    }

    if (bottom) {
      path.lineTo(size.width, size.height - edgeY());
      var x = size.width;
      while (x > 0) {
        final step = tooth * (0.55 + rng.nextDouble() * 0.7);
        x = math.max(0, x - step);
        path.lineTo(x, size.height - edgeY());
      }
    } else {
      path.lineTo(size.width, size.height);
      path.lineTo(0, size.height);
    }

    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant TornEdgeClipper oldClipper) {
    return oldClipper.top != top ||
        oldClipper.bottom != bottom ||
        oldClipper.seed != seed ||
        oldClipper.amplitude != amplitude ||
        oldClipper.tooth != tooth;
  }
}

/// Cut paper: a [PaperSurface] with torn edges, a pale fibre fringe showing
/// from beneath, and a short shadow falling down and right.
class TornPaper extends StatelessWidget {
  final Widget child;
  final Color? color;
  final bool tornTop;
  final bool tornBottom;
  final int seed;
  final double amplitude;
  final double tooth;
  final bool shadow;
  final double grain;

  const TornPaper({
    super.key,
    required this.child,
    this.color,
    this.tornTop = false,
    this.tornBottom = false,
    this.seed = 3,
    this.amplitude = 7,
    this.tooth = 16,
    this.shadow = true,
    this.grain = 1,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final sheetColor = color ?? palette.paper;
    final clipper = TornEdgeClipper(
      top: tornTop,
      bottom: tornBottom,
      seed: seed,
      amplitude: amplitude,
      tooth: tooth,
    );
    final topPad = tornTop ? (shadow ? 4.0 : 3.0) : 0.0;
    final bottomPad = tornBottom ? (shadow ? 7.0 : 4.0) : 0.0;

    return Padding(
      padding: EdgeInsets.only(top: topPad, bottom: bottomPad),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (shadow)
            Positioned.fill(
              child: Transform.translate(
                offset: const Offset(0, 5),
                child: ClipPath(
                  clipper: clipper,
                  child: ColoredBox(color: palette.ink.withAlpha(26)),
                ),
              ),
            ),
          Positioned.fill(
            child: Transform.translate(
              offset: Offset(0, tornTop && !tornBottom ? -2.5 : 2.5),
              child: ClipPath(
                clipper: clipper,
                child: ColoredBox(color: palette.fringe),
              ),
            ),
          ),
          ClipPath(
            clipper: clipper,
            child: PaperSurface(
              color: sheetColor,
              grain: grain,
              seed: seed + 19,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// A small piece of translucent-looking kraft/sand tape, used to pin a paper
/// slip in place. Purely decorative; never interactive.
class TapeStrip extends StatelessWidget {
  final double width;
  final double angle;
  final Color? color;

  const TapeStrip({super.key, this.width = 46, this.angle = -0.04, this.color});

  @override
  Widget build(BuildContext context) {
    final tapeColor = color ?? context.hum.sand;
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: width,
        height: 11,
        decoration: BoxDecoration(
          color: tapeColor.withAlpha(205),
          borderRadius: BorderRadius.circular(1.5),
        ),
      ),
    );
  }
}

/// The card-stock press: a paper face with a solid edge beneath it. Pressing
/// slides the face down over the edge; nothing animates layout size.
class HumPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color fill;
  final Color edgeColor;
  final BorderRadius borderRadius;
  final double edgeHeight;
  final EdgeInsetsGeometry padding;
  final double grain;
  final String? semanticLabel;

  const HumPressable({
    super.key,
    required this.child,
    required this.onTap,
    required this.fill,
    required this.edgeColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.edgeHeight = 5,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    this.grain = 0.8,
    this.semanticLabel,
  });

  @override
  State<HumPressable> createState() => _HumPressableState();
}

class _HumPressableState extends State<HumPressable> {
  bool _pressed = false;
  bool _focused = false;

  bool get _enabled => widget.onTap != null;

  @override
  Widget build(BuildContext context) {
    final face = Stack(
      children: [
        PaperSurface(
          color: widget.fill,
          borderRadius: widget.borderRadius,
          grain: widget.grain,
          child: Padding(padding: widget.padding, child: widget.child),
        ),
        if (_focused)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: widget.borderRadius,
                  border: Border.all(color: context.hum.focus, width: 2.5),
                ),
              ),
            ),
          ),
      ],
    );

    final movingFace = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(
        0,
        _pressed && _enabled ? widget.edgeHeight - 1 : 0,
        0,
      ),
      child: face,
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: _enabled,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) {
          if (_focused != value) setState(() => _focused = value);
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (_enabled) widget.onTap!.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
          onTap: widget.onTap,
          child: Opacity(
            opacity: _enabled ? 1 : 0.55,
            child: Padding(
              padding: EdgeInsets.only(bottom: widget.edgeHeight),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (widget.edgeHeight > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: widget.edgeHeight,
                      bottom: -widget.edgeHeight,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: widget.edgeColor,
                          borderRadius: widget.borderRadius,
                        ),
                      ),
                    ),
                  movingFace,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum HumButtonKind { primary, secondary }

/// Card-stock action button. Primary is the one pear action per screen;
/// secondary is a card sheet with a dark paper edge.
class HumPressButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final HumButtonKind kind;
  final bool expand;
  final bool loading;
  final Color? fill;
  final Color? edgeColor;
  final Color? foreground;

  const HumPressButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = HumButtonKind.primary,
    this.expand = false,
    this.loading = false,
    this.fill,
    this.edgeColor,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final primary = kind == HumButtonKind.primary;
    final fg = foreground ?? palette.ink;
    final button = HumPressable(
      onTap: onPressed,
      fill: fill ?? (primary ? palette.pear : palette.card),
      edgeColor: edgeColor ?? (primary ? palette.pearDeep : palette.edge),
      borderRadius: const BorderRadius.all(Radius.circular(16)),
      edgeHeight: 5,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      grain: primary ? 1 : 0.6,
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading) ...[
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
            ),
            const SizedBox(width: 9),
          ] else if (icon != null) ...[
            Icon(icon, size: 19, color: fg),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Chillax',
                fontWeight: FontWeight.w600,
                fontSize: 15,
                height: 1.15,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
    if (!expand) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}

/// Round pressable card-stock icon button used in headers and sheets.
class HumPressIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final Color? fill;
  final Color? foreground;
  final Color? edgeColor;
  final double size;
  final double iconSize;

  const HumPressIcon({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.fill,
    this.foreground,
    this.edgeColor,
    this.size = 44,
    this.iconSize = 21,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final button = HumPressable(
      onTap: onTap,
      fill: fill ?? palette.card,
      edgeColor: edgeColor ?? palette.edge,
      borderRadius: BorderRadius.circular(size),
      edgeHeight: 3,
      padding: EdgeInsets.zero,
      grain: 0.5,
      child: SizedBox(
        width: size,
        height: size,
        child: Icon(icon, size: iconSize, color: foreground ?? palette.ink),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// The chosen-pill pattern from Hum: unselected card stock, selected ink with
/// paper type. Keeps a constant height whether selected or not.
class HumSelectPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool dense;

  const HumSelectPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final fg = selected ? palette.paper : palette.ink;
    return HumPressable(
      onTap: onTap,
      fill: selected ? palette.ink : palette.card,
      edgeColor: selected ? palette.ink2 : palette.edge,
      borderRadius: const BorderRadius.all(Radius.circular(999)),
      edgeHeight: 3,
      grain: selected ? 0.4 : 0.5,
      padding: dense
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 15 : 17, color: fg),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Chillax',
              fontWeight: FontWeight.w600,
              fontSize: dense ? 12.5 : 13.5,
              height: 1.15,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
