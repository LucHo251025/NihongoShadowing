import 'package:flutter/material.dart';

/// Centers [child] and stops it from stretching across a wide window.
class ContentWidth extends StatelessWidget {
  static const maxWidth = 720.0;

  final Widget child;

  const ContentWidth({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: SizedBox(width: double.infinity, child: child),
        ),
      );
}
