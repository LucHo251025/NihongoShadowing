import 'dart:async';

import 'package:flutter/material.dart';

/// Shows that Gemini is still working, and for how long.
class YoutubeSubtitleWait extends StatefulWidget {
  const YoutubeSubtitleWait({super.key, required this.message});

  final String message;

  @override
  State<YoutubeSubtitleWait> createState() => _YoutubeSubtitleWaitState();
}

class _YoutubeSubtitleWaitState extends State<YoutubeSubtitleWait> {
  static const _usualSeconds = 45;

  int _seconds = 0;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
        const Duration(seconds: 1), (_) => setState(() => _seconds++));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              '${widget.message} $_seconds giây\n'
              '${_seconds < _usualSeconds ? 'Đoạn 2 phút thường mất khoảng 10 giây, 10 phút khoảng 30 giây.' : 'Gemini đang bận, app vẫn đang chờ. Bạn đừng đóng trang.'}',
            ),
          ),
        ],
      );
}
