import 'package:flutter/material.dart';

/// Places a page beside the sidebar, or full width when [leftInset] is 0.
///
/// The widgets around [child] are the same either way. A different tree would
/// rebuild the page and lose an open practice when the window changes size.
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.leftInset,
    required this.background,
    required this.child,
  });

  final double leftInset;
  final Color background;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Without the sidebar, the page handles the screen edges itself.
    final besideSidebar = leftInset > 0;
    return ColoredBox(
      color: background,
      child: SafeArea(
        left: besideSidebar,
        top: besideSidebar,
        right: besideSidebar,
        bottom: besideSidebar,
        child: Padding(
          padding: EdgeInsets.only(left: leftInset),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1600),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
