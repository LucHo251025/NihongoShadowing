import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'youtube_practice_card.dart';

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
    required this.action,
    required this.transcript,
  });

  static const _gap = 12.0;
  static const _panelGap = 20.0;
  static const _aspectRatio = 16 / 9;
  // YouTube needs 200, plus the loading line under the video.
  static const _minPlayerHeight = 204.0;
  static const _playbackHeight = 56.0;
  static const _twoPanelMinWidth = 800.0;
  static const _twoPanelMinHeight = 620.0;
  static const _videoBesideMinWidth = 440.0;
  static const _pinnedActionMinHeight = 520.0;

  /// Brings its own space below, because it is usually hidden.
  final Widget header;
  final Widget player;

  /// False when [player] is an error message that sizes itself.
  final bool playerHasFixedSize;

  /// Stays under the video, so it is in reach wherever the page is scrolled.
  final Widget playback;
  final Widget controls;

  /// The next step after practicing. Stays in reach when there is room.
  final Widget action;
  final PracticePanel transcript;

  Widget _video(double width, double maxHeight) => playerHasFixedSize
      ? SizedBox(
          height: math.max(
              _minPlayerHeight, math.min(width / _aspectRatio, maxHeight)),
          child: player)
      : player;

  Widget _videoWithPlayback(double width, double maxHeight) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [_video(width, maxHeight), playback],
      );

  Widget get _controlsCard => YoutubePracticeCard(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
          child: controls,
        ),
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
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 8,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _video((width - _panelGap) * 8 / 15, height * .5),
                    const SizedBox(height: _gap),
                    Expanded(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: YoutubePracticeCard(
                          child: SingleChildScrollView(
                            primary: false,
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                playback,
                                const SizedBox(height: 8),
                                controls,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: _gap),
                    action,
                  ],
                ),
              ),
              const SizedBox(width: _panelGap),
              Expanded(
                flex: 7,
                child: YoutubePracticeCard(child: transcript(context, true)),
              ),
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
            child: _videoWithPlayback(playerWidth, height - _playbackHeight)),
        const SizedBox(width: _panelGap),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                _controlsCard,
                const SizedBox(height: _gap),
                action,
                const SizedBox(height: _gap),
                YoutubePracticeCard(child: transcript(context, false)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVideoOnTop(BuildContext context, double width, double height) {
    final pinAction = height >= _pinnedActionMinHeight;
    final page = CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: header),
        PinnedHeaderSliver(
          child: ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: _videoWithPlayback(width, height / 2),
          ),
        ),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 4),
              _controlsCard,
              const SizedBox(height: _gap),
              if (!pinAction) ...[action, const SizedBox(height: _gap)],
              YoutubePracticeCard(child: transcript(context, false)),
              const SizedBox(height: _gap),
            ],
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: page),
        if (pinAction) ...[const SizedBox(height: 8), action],
      ],
    );
  }
}
