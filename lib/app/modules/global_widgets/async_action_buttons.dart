import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Shared async-action controls that bake in the three things easy to get
/// wrong when a tap triggers a wait: a visible spinner, a disabled state
/// (re-entrancy protection), and feedback that actually repaints.
///
/// Both widgets carry their own [Obx], so they repaint even inside render
/// layers that skip rebuilds for content-only changes — notably a
/// `SliverPersistentHeader` whose `shouldRebuild` keys on action *count*
/// (a bare reactive read placed in `extraActions` would never repaint the
/// icon→spinner swap). Drive them with a controller's `RxBool` busy flag;
/// the controller still owns setting/clearing it (in a `finally`) and any
/// cross-surface re-entrancy guard.
/// [AsyncIconButton.showSpinnerWhenBusy] and
/// [AsyncFilledButton.showSpinnerWhenBusy] let controls share a busy flag
/// while limiting loading feedback to the control doing the work. A gated
/// spinner disappears immediately when its predicate or busy flag clears.

/// [IconButton] that shows a spinner and disables itself while [busy] is true.
///
/// The spinner defaults to the ambient `IconTheme` colour, matching whatever
/// the surrounding icons use (`onPrimary` on the maroon form header, dark ink
/// on a white toolbar), so it stays visible without per-call contrast handling.
class AsyncIconButton extends StatelessWidget {
  final RxBool busy;
  final bool Function()? showSpinnerWhenBusy;
  final VoidCallback onPressed;
  final Widget icon;
  final String? tooltip;
  final Color? spinnerColor;
  final double spinnerSize;

  const AsyncIconButton({
    super.key,
    required this.busy,
    this.showSpinnerWhenBusy,
    required this.onPressed,
    required this.icon,
    this.tooltip,
    this.spinnerColor,
    this.spinnerSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isBusy = busy.value;
      final showSpinner = isBusy && (showSpinnerWhenBusy?.call() ?? true);
      return IconButton(
        tooltip: tooltip,
        onPressed: isBusy ? null : onPressed,
        icon: AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          reverseDuration: showSpinnerWhenBusy == null ? null : Duration.zero,
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: ScaleTransition(scale: animation, child: child)),
          child: showSpinner
              ? SizedBox(
                  key: const ValueKey('spinner'),
                  width: spinnerSize,
                  height: spinnerSize,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: spinnerColor ?? IconTheme.of(context).color,
                  ),
                )
              : KeyedSubtree(key: const ValueKey('icon'), child: icon),
        ),
      );
    });
  }
}

/// [FilledButton.icon] that shows a spinner + [loadingLabel] and disables
/// itself while [busy] is true.
///
/// The button is disabled while the spinner shows, so the spinner sits on the
/// *disabled* fill. It therefore defaults to the button's own disabled
/// foreground (from [style], then the theme's `FilledButtonThemeData`) at full
/// opacity, and to `colorScheme.onSurface` when neither sets one — the
/// Material disabled fill is a faint grey on which the old `onPrimary`
/// (white) default barely showed. A style that keeps the button coloured
/// while busy (`disabledBackgroundColor: primary`,
/// `disabledForegroundColor: onPrimary`) gets an `onPrimary` spinner.
class AsyncFilledButton extends StatelessWidget {
  final RxBool busy;

  /// False disables the button without a spinner.
  final bool enabled;
  final bool Function()? showSpinnerWhenBusy;
  final VoidCallback onPressed;
  final Widget icon;
  final String label;
  final String? loadingLabel;
  final ButtonStyle? style;
  final Color? spinnerColor;
  final double spinnerSize;

  const AsyncFilledButton({
    super.key,
    required this.busy,
    this.enabled = true,
    this.showSpinnerWhenBusy,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.loadingLabel,
    this.style,
    this.spinnerColor,
    this.spinnerSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isBusy = busy.value;
      final showSpinner = isBusy && (showSpinnerWhenBusy?.call() ?? true);
      return FilledButton.icon(
        onPressed: isBusy || !enabled ? null : onPressed,
        icon: AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          reverseDuration: showSpinnerWhenBusy == null ? null : Duration.zero,
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: ScaleTransition(scale: animation, child: child)),
          child: showSpinner
              ? SizedBox(
                  key: const ValueKey('spinner'),
                  width: spinnerSize,
                  height: spinnerSize,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: spinnerColor ??
                        defaultSpinnerColor(context, style),
                  ),
                )
              : KeyedSubtree(key: const ValueKey('icon'), child: icon),
        ),
        label: Text(showSpinner ? (loadingLabel ?? label) : label),
        style: style,
      );
    });
  }

  /// The spinner colour when none is given: the disabled foreground of
  /// [style] or the theme's filled-button style, opaque, else `onSurface`.
  static Color defaultSpinnerColor(BuildContext context, ButtonStyle? style) {
    const disabled = {WidgetState.disabled};
    final resolved =
        style?.foregroundColor?.resolve(disabled) ??
        FilledButtonTheme.of(context).style?.foregroundColor?.resolve(disabled);
    return (resolved ?? Theme.of(context).colorScheme.onSurface)
        .withValues(alpha: 1);
  }
}
