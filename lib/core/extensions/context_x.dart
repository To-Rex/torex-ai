import 'package:flutter/material.dart';

import '../theme/palette.dart';

/// Builds a localized, palette-aware failure string. Kept as a pure function
/// so it can be used from providers, widgets and tests alike.
extension PaletteX on BuildContext {
  Palette get colors => palette;
}

extension MediaX on BuildContext {
  bool get isTablet => MediaQuery.sizeOf(this).width >= 840;
  double get width => MediaQuery.sizeOf(this).width;
  double get height => MediaQuery.sizeOf(this).height;
  EdgeInsets get viewInsets => MediaQuery.viewInsetsOf(this);
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

extension SizedBoxX on num {
  SizedBox get vGap => SizedBox(height: toDouble());
  SizedBox get hGap => SizedBox(width: toDouble());
}
