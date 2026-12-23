import 'package:flutter/material.dart';

import '../domain/appearance.dart';
import '../l10n/strings_appearance.dart';
import 'hum.dart';
import 'hum_palette.dart';

/// Two-column (or single-column on very narrow layouts) picker of the Hum
/// paper palettes. Each card previews the palette's paper, card and accent
/// swatches while selection stays visible with a border and a check mark.
class PalettePicker extends StatelessWidget {
  final String selectedId;
  final ValueChanged<String>? onSelected;

  const PalettePicker({super.key, required this.selectedId, this.onSelected});

  @override
  Widget build(BuildContext context) {
    final ap = context.apS;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final twoColumns = constraints.maxWidth >= 220;
        final cardWidth = twoColumns
            ? (constraints.maxWidth - gap) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final id in appearancePaletteIds)
              SizedBox(
                width: cardWidth,
                child: PaletteCard(
                  paletteId: id,
                  name: ap.paletteName(id),
                  description: ap.paletteDescription(id),
                  selected: selectedId == id,
                  onTap: onSelected == null ? null : () => onSelected!(id),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A tappable paper card showing one palette's name, short description and a
/// five-swatch strip (paper, card, pear, blue, mint).
class PaletteCard extends StatelessWidget {
  final String paletteId;
  final String name;
  final String description;
  final bool selected;
  final VoidCallback? onTap;

  const PaletteCard({
    super.key,
    required this.paletteId,
    required this.name,
    required this.description,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final preview = HumPalettes.byId(paletteId);
    final theme = Theme.of(context);
    const radius = BorderRadius.all(Radius.circular(16));
    return Stack(
      children: [
        HumPressable(
          key: Key('palette_$paletteId'),
          onTap: onTap,
          fill: selected ? palette.paper2 : palette.card,
          edgeColor: selected ? palette.ink : palette.edge,
          borderRadius: radius,
          edgeHeight: 3,
          grain: 0.45,
          padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 13.5,
                        color: palette.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 17,
                      color: palette.ink,
                    )
                  else
                    const SizedBox(width: 17, height: 17),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.muted,
                  fontSize: 11.5,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 9),
              _SwatchStrip(palette: preview, border: palette.edge),
            ],
          ),
        ),
        if (selected)
          Positioned.fill(
            bottom: 3,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: palette.ink, width: 1.8),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SwatchStrip extends StatelessWidget {
  final HumPalette palette;
  final Color border;

  const _SwatchStrip({required this.palette, required this.border});

  @override
  Widget build(BuildContext context) {
    final colors = [
      palette.paper,
      palette.card,
      palette.pear,
      palette.blue,
      palette.mint,
    ];
    return Container(
      height: 18,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final color in colors) Expanded(child: ColoredBox(color: color)),
        ],
      ),
    );
  }
}
