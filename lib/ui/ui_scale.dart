import 'dart:ui' show DisplayFeature;

import 'package:flutter/material.dart';

/// Applies a whole-app UI zoom by laying the app out in a virtual logical
/// coordinate space (outer size / [scale]) and painting it scaled to fill the
/// real screen.
///
/// Padding, view insets, gesture insets and display feature bounds are scaled
/// into the same virtual space, while the text scaler and device pixel ratio
/// stay untouched so system accessibility and raster sharpness are preserved.
class UiScaleView extends StatelessWidget {
  static const Key viewKey = Key('ui_scale_view');

  final double scale;
  final Widget child;

  const UiScaleView({super.key, required this.scale, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!scale.isFinite || scale <= 0 || (scale - 1.0).abs() < 0.0001) {
      return child;
    }

    final media = MediaQuery.of(context);
    final size = media.size;
    final virtualSize = Size(size.width / scale, size.height / scale);

    final scaled = media.copyWith(
      size: virtualSize,
      padding: _scaleInsets(media.padding, scale),
      viewPadding: _scaleInsets(media.viewPadding, scale),
      viewInsets: _scaleInsets(media.viewInsets, scale),
      systemGestureInsets: _scaleInsets(media.systemGestureInsets, scale),
      displayFeatures: [
        for (final feature in media.displayFeatures)
          _scaleDisplayFeature(feature, scale),
      ],
    );

    return ClipRect(
      key: viewKey,
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: virtualSize.width,
          height: virtualSize.height,
          child: MediaQuery(data: scaled, child: child),
        ),
      ),
    );
  }

  static EdgeInsets _scaleInsets(EdgeInsets insets, double scale) {
    return EdgeInsets.fromLTRB(
      insets.left / scale,
      insets.top / scale,
      insets.right / scale,
      insets.bottom / scale,
    );
  }

  static DisplayFeature _scaleDisplayFeature(
    DisplayFeature feature,
    double scale,
  ) {
    final bounds = feature.bounds;
    return DisplayFeature(
      bounds: Rect.fromLTRB(
        bounds.left / scale,
        bounds.top / scale,
        bounds.right / scale,
        bounds.bottom / scale,
      ),
      type: feature.type,
      state: feature.state,
    );
  }
}
