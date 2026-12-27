import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Stops the video from taking clicks meant for a menu or dialog above it.
///
/// On the web the video is a page of its own, which gets every click inside its
/// frame, even where Flutter draws something on top.
class YoutubeClickShield extends StatelessWidget {
  const YoutubeClickShield({super.key});

  @override
  Widget build(BuildContext context) {
    final covered = !(ModalRoute.of(context)?.isCurrent ?? true);
    if (!kIsWeb || !covered) return const SizedBox.shrink();
    return HtmlElementView.fromTagName(tagName: 'div', isVisible: false);
  }
}
