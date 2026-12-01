import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Paints under the system gesture area without putting tab controls in it.
class HarmonyBottomDock extends StatelessWidget {
  const HarmonyBottomDock({
    super.key,
    required this.color,
    required this.child,
    this.filter,
  });

  final Color color;
  final Widget child;
  final ImageFilter? filter;

  @override
  Widget build(BuildContext context) {
    final systemColor = color.withAlpha(255);
    final dark =
        ThemeData.estimateBrightnessForColor(systemColor) == Brightness.dark;
    final systemInset = MediaQuery.paddingOf(context).bottom;
    final safeChild = SafeArea(top: false, bottom: false, child: child);
    final blur = filter;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: DecoratedBox(
        key: const ValueKey('harmony-bottom-dock'),
        decoration: BoxDecoration(color: blur == null ? color : null),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (blur == null)
              safeChild
            else
              ClipRect(
                child: BackdropFilter(
                  filter: blur,
                  child: ColoredBox(color: color, child: safeChild),
                ),
              ),
            if (systemInset > 0)
              SizedBox(
                width: double.infinity,
                height: systemInset,
                child: ColoredBox(color: systemColor),
              ),
          ],
        ),
      ),
    );
  }
}
