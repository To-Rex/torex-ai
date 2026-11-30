import 'package:flutter/material.dart';

/// Shared spacing scale — keeps rhythm consistent everywhere.
abstract final class Insets {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 44;

  static const EdgeInsets screen = EdgeInsets.symmetric(horizontal: xxl);
  static const EdgeInsets sheet = EdgeInsets.fromLTRB(xxl, xs, xxl, xxl);
}

abstract final class Radii {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 28;
  static const double pill = 999;
}

abstract final class Motion {
  static const fast = Duration(milliseconds: 140);
  static const base = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 360);
  static const theme = Duration(milliseconds: 320);

  static const Curve enter = Cubic(0.22, 1, 0.36, 1);
  static const Curve exit = Cubic(0.4, 0, 1, 1);
  static const Curve standard = Curves.easeOutCubic;
}

/// Layout breakpoints.
abstract final class Breakpoints {
  static const double tablet = 840;
  static const double desktop = 1180;
  static const double contentMax = 780;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tablet;
}
