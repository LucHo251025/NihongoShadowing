import 'package:flutter/material.dart';

import '../../../core/utils/sample_audio_player.dart';
import '../roleplay_service.dart';
import '../roleplay_theme.dart';

class RoleplayListenButton extends StatefulWidget {
  const RoleplayListenButton(
      {super.key,
      required this.text,
      this.compact = false,
      this.label = 'Nghe giọng bản xứ',
      this.foreground});

  final String text;
  final bool compact;
  final String label;
  final Color? foreground;

  @override
  State<RoleplayListenButton> createState() => _RoleplayListenButtonState();
}

class _RoleplayListenButtonState extends State<RoleplayListenButton> {
  SampleAudioPlayer? _player;
  bool _busy = false;

  Future<void> _listen() async {
    setState(() => _busy = true);
    try {
      final bytes = await RoleplayService.fetchVoice(widget.text);
      if (!mounted) return;
      await (_player ??= createSampleAudioPlayer()).play(bytes, onComplete: () {
        if (mounted) setState(() => _busy = false);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Không phát được giọng mẫu. Vui lòng thử lại.')),
      );
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = Icon(_busy ? Icons.more_horiz : Icons.volume_up_outlined);
    return widget.compact
        ? IconButton(
            tooltip: widget.label,
            style: IconButton.styleFrom(
              foregroundColor:
                  widget.foreground ?? RoleplayTheme.accentInk(context),
              minimumSize: const Size(
                  RoleplayTheme.controlSize, RoleplayTheme.controlSize),
              maximumSize: const Size(
                  RoleplayTheme.controlSize, RoleplayTheme.controlSize),
              shape: const CircleBorder(),
            ),
            onPressed: _busy ? null : _listen,
            icon: icon)
        : TextButton.icon(
            style: TextButton.styleFrom(
                foregroundColor:
                    widget.foreground ?? RoleplayTheme.accentInk(context)),
            onPressed: _busy ? null : _listen,
            icon: icon,
            label: Text(widget.label),
          );
  }
}
