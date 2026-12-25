import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A scrolling form body below the collapsing header.
class CrmFormTab extends StatelessWidget {
  const CrmFormTab({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => _KeepFieldInView(
    child: CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          sliver: SliverList.list(children: children),
        ),
      ],
    ),
  );
}

/// Keeps the field being typed in above the keyboard.
///
/// A focused field asks every scroll view around it to show it. The form
/// scrolls to it, then the [NestedScrollView] around the form answers as well
/// and thereby scrolls the form back to its top, with the field behind the
/// keyboard. This stops the request here and only folds the header if the
/// field is still too low.
class _KeepFieldInView extends SingleChildRenderObjectWidget {
  const _KeepFieldInView({required super.child});

  ScrollController? _header(BuildContext context) =>
      context.findAncestorStateOfType<NestedScrollViewState>()?.outerController;

  @override
  _RenderKeepFieldInView createRenderObject(BuildContext context) =>
      _RenderKeepFieldInView(_header(context));

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderKeepFieldInView renderObject,
  ) => renderObject.header = _header(context);
}

class _RenderKeepFieldInView extends RenderProxyBox {
  _RenderKeepFieldInView(this.header);

  ScrollController? header;

  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    final header = this.header;
    if (header == null || !header.hasClients || descendant == null) return;
    // While the header is unfolded, this much of the form is below the screen.
    final below = header.position.maxScrollExtent - header.offset;
    if (below <= 0) return;
    final shown = MatrixUtils.transformRect(
      descendant.getTransformTo(this),
      rect ?? descendant.paintBounds,
    );
    if (shown.bottom <= size.height - below) return;
    header.jumpTo(header.position.maxScrollExtent);
  }
}

/// Closes a tab's list, so that the user knows nothing more follows.
class CrmEndOfList extends StatelessWidget {
  const CrmEndOfList({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(
        'End of list',
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// A value under its label, so that neither is squeezed at large text sizes.
class CrmDetailRow extends StatelessWidget {
  const CrmDetailRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
