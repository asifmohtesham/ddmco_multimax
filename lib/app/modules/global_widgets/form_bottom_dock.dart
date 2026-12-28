import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';

/// Actions docked at the bottom of a form, in reach of the thumb. Give it to
/// [Scaffold.bottomNavigationBar]: it stays above the keyboard and clear of
/// the system navigation bar.
class FormBottomDock extends StatelessWidget {
  const FormBottomDock({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final below = math.max(
      MediaQuery.viewInsetsOf(context).bottom,
      MediaQuery.viewPaddingOf(context).bottom,
    );
    return Material(
      color: scheme.fg,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.border)),
        ),
        padding: EdgeInsets.fromLTRB(
          AppSpace.s3,
          AppSpace.s2,
          AppSpace.s3,
          AppSpace.s2 + below,
        ),
        child: child,
      ),
    );
  }
}
