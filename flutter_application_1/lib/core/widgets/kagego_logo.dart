import 'package:flutter/material.dart';

/// The KageGo app icon: a sakura with a play button on a red rounded square.
class KageGoLogo extends StatelessWidget {
  const KageGoLogo({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/kagego_logo.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'KageGo',
    );
  }
}
