import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A strip of [height] that stays right under the pinned slivers before it and
/// takes no room of its own: the slivers after it scroll below the strip, and a
/// pinned one stops under it, whether or not [child] shows anything.
class PinnedOverlaySliver extends SingleChildRenderObjectWidget {
  const PinnedOverlaySliver({
    super.key,
    required this.height,
    required Widget super.child,
  });

  final double height;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPinnedOverlaySliver(height);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _RenderPinnedOverlaySliver).height = height;
}

class _RenderPinnedOverlaySliver extends RenderSliverSingleBoxAdapter {
  _RenderPinnedOverlaySliver(this._height);

  double _height;
  set height(double value) {
    if (value == _height) return;
    _height = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(
      constraints.asBoxConstraints(minExtent: _height, maxExtent: _height),
    );
    final overlap = math.max(0.0, constraints.overlap);
    final painted = (constraints.remainingPaintExtent - overlap).clamp(
      0.0,
      _height,
    );
    geometry = SliverGeometry(
      paintOrigin: overlap,
      paintExtent: painted,
      maxPaintExtent: _height,
      layoutExtent: 0,
      hitTestExtent: painted,
      maxScrollObstructionExtent: _height,
      hasVisualOverflow: painted < _height,
    );
  }

  @override
  double childMainAxisPosition(RenderBox child) => 0;
}

/// Tells [onHeight] how high [child] is, after the frame in which it changes.
class HeightReporter extends SingleChildRenderObjectWidget {
  const HeightReporter({
    super.key,
    required this.onHeight,
    required Widget super.child,
  });

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightReporter(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _RenderHeightReporter).onHeight = onHeight;
}

class _RenderHeightReporter extends RenderProxyBox {
  _RenderHeightReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onHeight(height);
    });
  }
}
