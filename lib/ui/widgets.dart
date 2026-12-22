import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/database.dart';
import '../l10n/strings.dart';
import 'hum.dart';
import 'theme.dart';

/// Hum's die-cut brand sticker: a coral scalloped seal with a paper "B".
class BrandMark extends StatelessWidget {
  final double size;

  const BrandMark({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final clipper = _StickerClipper();
    return SizedBox(
      width: size + 4,
      height: size + 4,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: const Offset(1.5, 2.5),
            child: ClipPath(
              clipper: clipper,
              child: SizedBox(
                width: size,
                height: size,
                child: ColoredBox(color: AppColors.ink.withAlpha(36)),
              ),
            ),
          ),
          Transform.translate(
            offset: const Offset(-1.4, -1.4),
            child: ClipPath(
              clipper: clipper,
              child: SizedBox(
                width: size,
                height: size,
                child: const ColoredBox(color: AppColors.fringe),
              ),
            ),
          ),
          Transform.rotate(
            angle: -0.09,
            child: ClipPath(
              clipper: clipper,
              child: SizedBox(
                width: size,
                height: size,
                child: PaperSurface(
                  color: AppColors.coral,
                  seed: 4,
                  grain: 1.2,
                  child: Center(
                    child: Text(
                      'B',
                      style: TextStyle(
                        fontFamily: 'Chillax',
                        fontWeight: FontWeight.w600,
                        fontSize: size * 0.5,
                        height: 1.0,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StickerClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    const petals = 14;
    final center = size.center(Offset.zero);
    final rx = size.width / 2;
    final ry = size.height / 2;
    final path = Path();
    const steps = petals * 2;
    for (var i = 0; i < steps; i++) {
      final angle = -1.5707963 + (i * 6.2831853 / steps);
      final outer = i.isEven;
      final scale = outer ? 1.0 : 0.90;
      final x = center.dx + rx * scale * math.cos(angle);
      final y = center.dy + ry * scale * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant _StickerClipper oldClipper) => false;
}

class AppScreenHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;

  const AppScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        style: Theme.of(context).textTheme.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
            for (final action in actions) ...[
              const SizedBox(width: 8),
              action,
            ],
          ],
        ),
      ),
    );
  }
}

class CircleIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final Color? foreground;
  final Color? background;
  final double size;

  const CircleIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.foreground,
    this.background,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    return HumPressIcon(
      icon: icon,
      onTap: onTap,
      tooltip: tooltip,
      fill: background ?? AppColors.card,
      foreground: foreground ?? AppColors.ink,
      edgeColor: background == null
          ? AppColors.edge
          : AppColors.ink.withAlpha(45),
      size: size,
      iconSize: size * 0.46,
    );
  }
}

/// Paper surface or card-stock control, depending on whether it is tappable.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color,
    this.onTap,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(24);
    final fill = color ?? AppColors.card;

    if (onTap != null) {
      return HumPressable(
        onTap: onTap,
        fill: fill,
        edgeColor: AppColors.edge,
        borderRadius: radius,
        edgeHeight: 4,
        padding: padding,
        child: child,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withAlpha(16),
            blurRadius: 18,
            offset: const Offset(0, 6),
            spreadRadius: -6,
          ),
          BoxShadow(
            color: AppColors.ink.withAlpha(8),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: PaperSurface(
        color: fill,
        borderRadius: radius,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Small card-stock label, sentence case by contract. Callers pass the
/// already-localized label; [Pill] never uppercases or tracks it.
class Pill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? foreground;
  final Color? background;
  final EdgeInsetsGeometry padding;

  const Pill({
    super.key,
    required this.label,
    this.icon,
    this.foreground,
    this.background,
    this.padding = const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
  });

  @override
  Widget build(BuildContext context) {
    final fg = foreground ?? AppColors.ink2;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: background ?? AppColors.paper2,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: fg,
                fontFamily: 'Chillax',
                fontWeight: FontWeight.w600,
                fontSize: 12,
                height: 1.12,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// A group's identity in Hum: no emoji, just a card-stock letter tile in one
/// of the paper stocks. Older emoji/colour fields in the database stay for
/// backup fidelity but never render.
class GroupMark extends StatelessWidget {
  final String name;
  final int? colorValue;
  final double size;

  const GroupMark({
    super.key,
    required this.name,
    this.colorValue,
    this.size = 46,
  });

  @override
  Widget build(BuildContext context) {
    final stock = humGroupStock(name, colorValue);
    final letter = _letter(name);
    final radius = BorderRadius.circular(size * 0.28);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withAlpha(30),
            offset: Offset(0, size * 0.065),
            blurRadius: 0,
          ),
        ],
      ),
      child: PaperSurface(
        color: Color(stock),
        borderRadius: radius,
        seed: name.codeUnits.fold<int>(3, (a, b) => (a * 31 + b) & 0x7fffffff),
        child: Center(
          child: Text(
            letter,
            style: TextStyle(
              fontFamily: 'Chillax',
              fontWeight: FontWeight.w600,
              fontSize: size * 0.46,
              height: 1.0,
              color: AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }

  String _letter(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '?';
    final match = RegExp(r'[A-Za-z0-9]').firstMatch(trimmed);
    final char = match?.group(0) ?? trimmed.substring(0, 1);
    return char.toUpperCase();
  }
}

Color budgetStatusColor(double ratio) {
  if (ratio > 1) return AppColors.danger;
  if (ratio >= 0.8) return AppColors.amberInk;
  return AppColors.mintDeep;
}

Color budgetStatusSoftColor(double ratio) {
  if (ratio > 1) return AppColors.dangerSoft;
  if (ratio >= 0.8) return AppColors.sandSoft;
  return AppColors.mintSoft;
}

class BudgetBar extends StatelessWidget {
  final double ratio;
  final Color? color;
  final Color? trackColor;
  final double height;

  const BudgetBar({
    super.key,
    required this.ratio,
    this.color,
    this.trackColor,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = ratio.isFinite ? ratio.clamp(0.0, 1.0) : 0.0;
    final barColor = color ?? budgetStatusColor(ratio);
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: height,
        color: trackColor ?? AppColors.paper3,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: clamped.toDouble(),
          child: ColoredBox(color: barColor),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  const SectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(2, 10, 2, 10),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Cut-paper motif for empty states, built from type and paper only.
class HumEmptyArt extends StatelessWidget {
  final String glyph;
  final Color? field;

  const HumEmptyArt({
    super.key,
    required this.glyph,
    this.field,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 176,
      height: 138,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: const Offset(9, 2),
            child: Transform.rotate(
              angle: 0.09,
              child: const TornPaper(
                color: AppColors.sugar,
                tornBottom: true,
                amplitude: 6,
                tooth: 12,
                seed: 8,
                shadow: false,
                child: SizedBox(width: 126, height: 98),
              ),
            ),
          ),
          Transform.translate(
            offset: const Offset(-2, -2),
            child: Transform.rotate(
              angle: -0.035,
              child: TornPaper(
                color: field ?? AppColors.card,
                tornBottom: true,
                amplitude: 7,
                tooth: 13,
                seed: 3,
                child: SizedBox(
                  width: 142,
                  height: 104,
                  child: Center(
                    child: Text(
                      glyph,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Chillax',
                        fontWeight: FontWeight.w600,
                        fontSize: glyph.length > 2 ? 32 : 48,
                        height: 1.0,
                        letterSpacing: -1.0,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Positioned(
            top: 0,
            child: TapeStrip(width: 46, angle: -0.07),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final String glyph;
  final Color? field;
  final String title;
  final String body;
  final Widget? action;

  const EmptyState({
    super.key,
    this.glyph = 'Rp',
    this.field,
    required this.title,
    required this.body,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            HumEmptyArt(glyph: glyph, field: field),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                body,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.muted,
                      height: 1.5,
                    ),
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: 22),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  String? cancelLabel,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) {
      final s = context.s;
      return AlertDialog(
        title: Text(title),
        content: Text(body),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(cancelLabel ?? s.cancel),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: AppColors.danger,
                    foregroundColor: AppColors.paper,
                  )
                : null,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

void showAppSnack(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Bottom sheets are torn-top Hum paper, not generic rounded white panels.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: true,
    backgroundColor: AppColors.transparent,
    barrierColor: AppColors.ink.withAlpha(90),
    builder: (sheetContext) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: TornPaper(
          tornTop: true,
          amplitude: 8,
          tooth: 15,
          seed: 5,
          color: AppColors.paper,
          shadow: false,
          child: SafeArea(
            top: false,
            child: builder(sheetContext),
          ),
        ),
      );
    },
  );
}

class SheetHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onClose;

  const SheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
      child: Column(
        children: [
          const TapeStrip(width: 44, angle: -0.035),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          subtitle!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onClose ?? () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
                tooltip: context.s.close,
                color: AppColors.ink,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<String?> showGroupPickerSheet(
  BuildContext context, {
  required List<ExpenseGroup> groups,
  String? selectedId,
}) {
  final s = context.s;
  return showAppSheet<String>(
    context: context,
    builder: (sheetContext) {
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(title: s.formPickGroupTitle),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                itemCount: groups.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final group = groups[index];
                  final selected = group.id == selectedId;
                  return HumPressable(
                    onTap: () => Navigator.of(sheetContext).pop(group.id),
                    fill: selected ? AppColors.pear : AppColors.card,
                    edgeColor: selected ? AppColors.pearDeep : AppColors.edge,
                    borderRadius: BorderRadius.circular(16),
                    edgeHeight: 4,
                    grain: selected ? 1 : 0.5,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        GroupMark(
                          name: group.name,
                          colorValue: group.colorValue,
                          size: 38,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            group.name,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        if (selected)
                          const Icon(Icons.check_rounded,
                              color: AppColors.ink),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}
