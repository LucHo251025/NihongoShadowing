import 'dart:math' as math;

import 'package:flutter/material.dart';

typedef PracticePanel = Widget Function(BuildContext context, bool scrollable);

/// Arranges the practice page so the video never scrolls.
///
/// On phones and tablets the player is drawn in an overlay above the whole app,
/// so a video that scrolls away would cover the app bar.
class YoutubePracticeLayout extends StatelessWidget {
  const YoutubePracticeLayout({
    super.key,
    required this.header,
    required this.player,
    required this.playerHasFixedSize,
    required this.playback,
    required this.controls,
    required this.transcript,
  });

  static const _gap = 20.0;
  static const _panelGap = 24.0;
  static const _aspectRatio = 16 / 9;
  // YouTube needs 200, plus the loading line under the video.
  static const _minPlayerHeight = 204.0;
  static const _playbackHeight = 56.0;
  static const _twoPanelMinWidth = 800.0;
  static const _twoPanelMinHeight = 620.0;
  static const _videoBesideMinWidth = 440.0;

  final Widget header;
  final Widget player;

  /// False when [player] is an error message that sizes itself.
  final bool playerHasFixedSize;

  /// Stays under the video, so it is in reach wherever the page is scrolled.
  final Widget playback;
  final PracticePanel controls;
  final PracticePanel transcript;

  Widget _player(double width, double maxHeight) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (playerHasFixedSize)
            SizedBox(
                height: math.max(_minPlayerHeight,
                    math.min(width / _aspectRatio, maxHeight)),
                child: player)
          else
            player,
          playback,
        ],
      );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      if (width >= _twoPanelMinWidth && height >= _twoPanelMinHeight) {
        return _buildTwoPanels(context, width, height);
      }
      if (width > height && width >= _videoBesideMinWidth) {
        return _buildVideoBeside(context, width, height);
      }
      return _buildVideoOnTop(context, width, height);
    });
  }

  Widget _buildTwoPanels(BuildContext context, double width, double height) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: _gap),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _player(width * .6, height * .42),
                    const SizedBox(height: _gap),
                    Expanded(child: controls(context, true)),
                  ],
                ),
              ),
              const VerticalDivider(width: _panelGap),
              Expanded(flex: 2, child: transcript(context, true)),
            ],
          ),
        ),
      ],
    );
  }

  /// A phone held sideways: too short to keep the video above anything.
  Widget _buildVideoBeside(BuildContext context, double width, double height) {
    final playerWidth = (width - _panelGap) / 2;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
            width: playerWidth,
            child: _player(playerWidth, height - _playbackHeight)),
        const SizedBox(width: _panelGap),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: _gap),
                controls(context, false),
                const SizedBox(height: _panelGap),
                transcript(context, false),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVideoOnTop(BuildContext context, double width, double height) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: _gap),
            child: header,
          ),
        ),
        PinnedHeaderSliver(
          child: ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: _player(width, height / 2),
          ),
        ),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: _gap),
              controls(context, false),
              const SizedBox(height: _panelGap),
              transcript(context, false),
            ],
          ),
        ),
      ],
    );
  }
}
