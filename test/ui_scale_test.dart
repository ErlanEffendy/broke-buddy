import 'dart:ui' as ui;

import 'package:broke_buddy/ui/ui_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void _setPhoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _TapProbe extends StatefulWidget {
  const _TapProbe();

  @override
  State<_TapProbe> createState() => _TapProbeState();
}

class _TapProbeState extends State<_TapProbe> {
  int taps = 0;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomRight,
      child: GestureDetector(
        key: const Key('tap_target'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => taps++),
        child: SizedBox(
          width: 50,
          height: 50,
          child: Center(child: Text('taps: $taps')),
        ),
      ),
    );
  }
}

void main() {
  testWidgets('scale 1.0 returns child unchanged without a FittedBox', (
    tester,
  ) async {
    _setPhoneView(tester);
    late MediaQueryData inner;
    await tester.pumpWidget(
      MaterialApp(
        home: UiScaleView(
          scale: 1.0,
          child: Builder(
            builder: (context) {
              inner = MediaQuery.of(context);
              return const ColoredBox(color: Colors.white);
            },
          ),
        ),
      ),
    );
    expect(find.byType(FittedBox), findsNothing);
    expect(find.byKey(const Key('ui_scale_view')), findsNothing);
    expect(inner.size, const Size(390, 844));
  });

  testWidgets('non-finite scales and near-1 scales return child unchanged', (
    tester,
  ) async {
    _setPhoneView(tester);
    for (final scale in [double.nan, double.infinity, 1.00005, 0.99995]) {
      await tester.pumpWidget(
        MaterialApp(
          home: UiScaleView(scale: scale, child: const SizedBox.expand()),
        ),
      );
      expect(
        find.byKey(UiScaleView.viewKey),
        findsNothing,
        reason: 'scale $scale should bypass scaling',
      );
    }
  });

  testWidgets('scale 1.25 lays out in virtual size and scales geometry', (
    tester,
  ) async {
    _setPhoneView(tester);
    late MediaQueryData inner;
    const outerPadding = EdgeInsets.fromLTRB(16, 32, 8, 40);
    const outerViewPadding = EdgeInsets.fromLTRB(20, 40, 10, 60);
    const outerViewInsets = EdgeInsets.only(bottom: 100);
    const outerGestureInsets = EdgeInsets.only(left: 12, right: 24);
    const feature = ui.DisplayFeature(
      bounds: Rect.fromLTRB(0, 400, 390, 440),
      type: ui.DisplayFeatureType.cutout,
      state: ui.DisplayFeatureState.unknown,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (outerContext) {
            final outer = MediaQuery.of(outerContext);
            return MediaQuery(
              data: outer.copyWith(
                padding: outerPadding,
                viewPadding: outerViewPadding,
                viewInsets: outerViewInsets,
                systemGestureInsets: outerGestureInsets,
                displayFeatures: const [feature],
                textScaler: const TextScaler.linear(1.3),
                devicePixelRatio: 2.0,
              ),
              child: UiScaleView(
                scale: 1.25,
                child: Builder(
                  builder: (context) {
                    inner = MediaQuery.of(context);
                    return const SizedBox.expand();
                  },
                ),
              ),
            );
          },
        ),
      ),
    );

    expect(find.byKey(const Key('ui_scale_view')), findsOneWidget);
    expect(find.byKey(UiScaleView.viewKey), findsOneWidget);
    expect(find.byType(FittedBox), findsOneWidget);

    expect(inner.size.width, closeTo(390 / 1.25, 1e-9));
    expect(inner.size.height, closeTo(844 / 1.25, 1e-9));

    expect(inner.padding.left, closeTo(16 / 1.25, 1e-9));
    expect(inner.padding.top, closeTo(32 / 1.25, 1e-9));
    expect(inner.padding.right, closeTo(8 / 1.25, 1e-9));
    expect(inner.padding.bottom, closeTo(40 / 1.25, 1e-9));

    expect(inner.viewPadding.left, closeTo(20 / 1.25, 1e-9));
    expect(inner.viewPadding.top, closeTo(40 / 1.25, 1e-9));
    expect(inner.viewPadding.right, closeTo(10 / 1.25, 1e-9));
    expect(inner.viewPadding.bottom, closeTo(60 / 1.25, 1e-9));

    expect(inner.viewInsets.bottom, closeTo(100 / 1.25, 1e-9));
    expect(inner.viewInsets.top, 0);
    expect(inner.systemGestureInsets.left, closeTo(12 / 1.25, 1e-9));
    expect(inner.systemGestureInsets.right, closeTo(24 / 1.25, 1e-9));

    expect(inner.displayFeatures, hasLength(1));
    final scaledFeature = inner.displayFeatures.single;
    expect(scaledFeature.bounds, const Rect.fromLTRB(0, 320, 312, 352));
    expect(scaledFeature.type, ui.DisplayFeatureType.cutout);
    expect(scaledFeature.state, ui.DisplayFeatureState.unknown);

    // Text accessibility scaling and physical DPR pass through unchanged.
    expect(inner.textScaler.scale(10), closeTo(13.0, 1e-9));
    expect(inner.devicePixelRatio, 2.0);
  });

  testWidgets('scale 1.25 hit-tests taps at transformed positions', (
    tester,
  ) async {
    _setPhoneView(tester);
    await tester.pumpWidget(
      const MaterialApp(home: UiScaleView(scale: 1.25, child: _TapProbe())),
    );
    expect(find.text('taps: 0'), findsOneWidget);

    // Virtual target is bottom-right 50x50; physical is 62.5x62.5 at the
    // bottom-right of the 390x844 view.
    await tester.tapAt(const Offset(380, 834));
    await tester.pump();
    expect(find.text('taps: 1'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    expect(find.text('taps: 1'), findsOneWidget);
  });

  testWidgets('scale 0.9 enlarges virtual space and still handles taps', (
    tester,
  ) async {
    _setPhoneView(tester);
    late MediaQueryData inner;
    await tester.pumpWidget(
      MaterialApp(
        home: UiScaleView(
          scale: 0.9,
          child: Builder(
            builder: (context) {
              inner = MediaQuery.of(context);
              return const _TapProbe();
            },
          ),
        ),
      ),
    );

    expect(find.byKey(UiScaleView.viewKey), findsOneWidget);
    expect(find.byType(FittedBox), findsOneWidget);
    expect(inner.size.width, closeTo(390 / 0.9, 1e-9));
    expect(inner.size.height, closeTo(844 / 0.9, 1e-9));

    // Physical target is bottom-right 45x45 of the 390x844 view.
    await tester.tapAt(const Offset(380, 834));
    await tester.pump();
    expect(find.text('taps: 1'), findsOneWidget);
  });
}
