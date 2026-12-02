import 'package:flutter/widgets.dart';

import '../theme/dimensions.dart';

/// Centres page content and stops it from stretching on a tablet or a wide
/// desktop window.
///
/// A list that runs edge to edge on a 12-inch screen is hard to read: the eye
/// loses its place between lines. Every secondary screen wraps its body in this
/// so the reading measure stays the same from a phone up.
///
/// [maxWidth] defaults to the shared content width; screens with denser content
/// (the cost table) can widen it a little.
class ResponsiveBody extends StatelessWidget {
  const ResponsiveBody({
    super.key,
    required this.child,
    this.maxWidth = Breakpoints.contentMax,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// True when the window is wide enough for two columns of content.
bool isWideLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= Breakpoints.tablet;
