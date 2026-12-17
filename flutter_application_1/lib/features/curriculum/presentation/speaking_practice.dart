import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'japanese_text.dart';

class SpeakingPractice extends StatefulWidget {
  const SpeakingPractice({
    super.key,
    required this.cards,
    required this.objective,
    required this.onSpeak,
    required this.audioPlaying,
    required this.onClose,
  });

  final List<Map> cards;
  final String objective;
  final ValueChanged<String> onSpeak;
  final bool audioPlaying;
  final VoidCallback onClose;

  @override
  State<SpeakingPractice> createState() => _SpeakingPracticeState();
}

class _SpeakingPracticeState extends State<SpeakingPractice> {
  final _speech = SpeechToText();
  int _index = 0;
  bool _showModel = false;
  bool _starting = false;
  String _transcript = '';
  String? _error;

  @override
  void dispose() {
    _speech.cancel();
    super.dispose();
  }

  Future<void> _record() async {
    if (_speech.isListening) {
      await _speech.stop();
      if (mounted) setState(() {});
      return;
    }
    setState(() {
      _starting = true;
      _error = null;
      _transcript = '';
    });
    try {
      final available = await _speech.initialize(onStatus: (_) {
        if (mounted) setState(() {});
      }, onError: (_) {
        if (mounted) {
          setState(() => _error =
              'Chưa nhận diện được. Bạn có thể nói lại hoặc tự đối chiếu câu mẫu.');
        }
      });
      if (!mounted) return;
      if (!available) throw StateError('Speech unavailable');
      final locales = await _speech.locales();
      if (!mounted) return;
      final japanese = locales
          .where((locale) => locale.localeId.toLowerCase().startsWith('ja'))
          .firstOrNull;
      await _speech.listen(
          listenOptions: SpeechListenOptions(
              localeId: japanese?.localeId ?? 'ja-JP',
              listenMode: ListenMode.confirmation),
          onResult: (result) {
            if (mounted) setState(() => _transcript = result.recognizedWords);
          });
      if (!mounted) await _speech.cancel();
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Không dùng được micro tiếng Nhật trên thiết bị này. Hãy nói rồi tự đối chiếu câu mẫu.');
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.cards[_index];
    final listening = _speech.isListening;
    final busy = listening || _starting;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Nghe và đáp', style: Theme.of(context).textTheme.headlineSmall),
      Text('${widget.objective} · Lượt ${_index + 1}/${widget.cards.length}'),
      const SizedBox(height: 12),
      FilledButton.tonalIcon(
        onPressed: busy || widget.audioPlaying
            ? null
            : () => widget.onSpeak(card['question_ja'] as String),
        icon: const Icon(Icons.volume_up_outlined),
        label: const Text('Nghe câu hỏi'),
      ),
      const SizedBox(height: 8),
      Text('Gợi ý trả lời: ${card['cue_vi']}'),
      const Text('Tự nói trước khi xem mẫu. Sau đó đổi thời gian, đồ vật hoặc người trong câu để luyện lại.'),
      TextButton.icon(
        onPressed: _starting || widget.audioPlaying ? null : _record,
        icon: Icon(listening ? Icons.stop_circle_outlined : Icons.mic_none),
        label: Text(listening ? 'Dừng micro' : 'Nói bằng micro'),
      ),
      if (_error != null) Text(_error!),
      if (_transcript.isNotEmpty) JapaneseText('Micro nghe được: $_transcript'),
      if (_showModel) ...[
        JapaneseText(card['question_ja'] as String),
        if (card['question_vi'] case final String questionMeaning)
          Text(questionMeaning),
        JapaneseText(card['model_ja'] as String,
            style: Theme.of(context).textTheme.titleLarge),
        if (card['model_vi'] case final String modelMeaning)
          Text(modelMeaning),
        TextButton(
          onPressed: busy || widget.audioPlaying
              ? null
              : () => widget.onSpeak(card['model_ja'] as String),
          child: const Text('Nghe câu trả lời mẫu'),
        ),
      ] else
        OutlinedButton(
          onPressed: busy ? null : () => setState(() => _showModel = true),
          child: const Text('Đã nói · Xem câu mẫu'),
        ),
      if (_index + 1 < widget.cards.length)
        TextButton(
          onPressed: busy || widget.audioPlaying
              ? null
              : () => setState(() {
                    _index++;
                    _showModel = false;
                    _transcript = '';
                    _error = null;
                  }),
          child: const Text('Câu tiếp theo'),
        ),
      TextButton(
          onPressed: busy ? null : widget.onClose,
          child: const Text('Về bài học')),
    ]);
  }
}
