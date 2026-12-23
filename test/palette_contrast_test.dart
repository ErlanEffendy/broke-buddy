import 'dart:math' as math;

import 'package:broke_buddy/ui/hum_palette.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  for (final entry in HumPalettes.values.entries) {
    final id = entry.key;
    final p = entry.value;

    test('$id keeps normal text contrast at least 4.5:1 on paper surfaces', () {
      for (final bg in [p.paper, p.paper2, p.card]) {
        expect(contrast(p.ink, bg), greaterThanOrEqualTo(4.5));
        expect(contrast(p.ink2, bg), greaterThanOrEqualTo(4.5));
        expect(contrast(p.muted, bg), greaterThanOrEqualTo(4.5));
      }
    });

    test('$id keeps links and semantic text readable', () {
      for (final bg in [p.paper, p.paper2, p.card]) {
        expect(contrast(p.blue, bg), greaterThanOrEqualTo(4.5));
        expect(contrast(p.mintDeep, bg), greaterThanOrEqualTo(4.5));
        expect(contrast(p.amberInk, bg), greaterThanOrEqualTo(4.5));
        expect(contrast(p.danger, bg), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(p.ink, p.pear), greaterThanOrEqualTo(4.5));
      expect(contrast(p.mintDeep, p.mintSoft), greaterThanOrEqualTo(4.5));
      expect(contrast(p.amberInk, p.sandSoft), greaterThanOrEqualTo(4.5));
      expect(contrast(p.danger, p.dangerSoft), greaterThanOrEqualTo(4.5));
      // Badge, chip, and highlight pairs used on tinted paper stocks.
      expect(contrast(p.blue, p.sugar), greaterThanOrEqualTo(4.5));
      expect(contrast(p.ink, p.sugar), greaterThanOrEqualTo(4.5));
      expect(contrast(p.ink, p.mintSoft), greaterThanOrEqualTo(4.5));
      expect(contrast(p.ink, p.sandSoft), greaterThanOrEqualTo(4.5));
      expect(contrast(p.ink, p.paper3), greaterThanOrEqualTo(4.5));
    });

    test('$id keeps large accents and focus colours at least 3:1', () {
      for (final bg in [p.paper, p.card]) {
        expect(contrast(p.blue, bg), greaterThanOrEqualTo(3));
        expect(contrast(p.focus, bg), greaterThanOrEqualTo(3));
      }
      expect(contrast(p.ink, p.pear), greaterThanOrEqualTo(3));
    });
  }
}
