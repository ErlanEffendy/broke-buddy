import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../domain/amount_expression.dart';
import '../l10n/strings_templates.dart';
import 'theme.dart';

/// Whether [input] contains an arithmetic operator or a standalone `x`
/// multiplication token. Plain amounts such as `25rb` or `Rp 75.000` return
/// false.
bool amountExpressionHasOperator(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return false;
  for (final token in trimmed.split(RegExp(r'\s+'))) {
    if (token.contains('+') ||
        token.contains('-') ||
        token.contains('*') ||
        token.contains('/') ||
        token.contains('×') ||
        token.contains('÷')) {
      return true;
    }
    if (token == 'x' || token == 'X') return true;
  }
  return false;
}

/// Amount input that accepts both plain amounts and arithmetic expressions.
///
/// The widget key is forwarded to the inner [TextField] so tests and callers
/// can find the actual editable field by key.
class AmountExpressionField extends StatelessWidget {
  final TextEditingController controller;
  final String? label;
  final String? hint;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final bool enabled;
  final Key? _fieldKey;

  // The key belongs to the inner editable field, not the wrapper widget.
  // ignore: use_key_in_widget_constructors
  const AmountExpressionField({
    Key? key,
    required this.controller,
    this.label,
    this.hint,
    this.errorText,
    this.onChanged,
    this.autofocus = false,
    this.textInputAction,
    this.enabled = true,
  }) : _fieldKey = key;

  @override
  Widget build(BuildContext context) {
    final tS = context.tS;
    final theme = Theme.of(context);
    final palette = context.hum;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final trimmed = value.text.trim();
        final evaluated = trimmed.isEmpty
            ? null
            : evaluateAmountExpression(trimmed);
        final hasOperator = amountExpressionHasOperator(trimmed);
        String? inlineError = errorText;
        if (inlineError == null && trimmed.isNotEmpty && evaluated == null) {
          inlineError = tS.amountExpressionError(
            validateAmountExpression(trimmed) ?? 'invalidAmount',
          );
        }
        final preview = hasOperator ? evaluated : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: _fieldKey,
              controller: controller,
              enabled: enabled,
              autofocus: autofocus,
              keyboardType: TextInputType.text,
              textInputAction: textInputAction,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              enableSuggestions: false,
              style: TextStyle(
                fontFamily: 'Chillax',
                fontSize: 26,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.5,
                color: palette.ink,
              ),
              decoration: InputDecoration(
                labelText: label,
                prefixText: 'Rp ',
                prefixStyle: TextStyle(
                  fontFamily: 'Chillax',
                  fontSize: 21,
                  fontWeight: FontWeight.w600,
                  color: palette.muted,
                ),
                hintText: hint,
                hintStyle: TextStyle(
                  fontFamily: 'Chillax',
                  fontSize: 22,
                  fontWeight: FontWeight.w500,
                  color: palette.muted,
                ),
                errorText: inlineError,
                errorMaxLines: 2,
              ),
              onChanged: onChanged,
            ),
            if (preview != null && preview > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 4),
                child: Text(
                  '= ${formatRupiah(preview)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.mintDeep,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
