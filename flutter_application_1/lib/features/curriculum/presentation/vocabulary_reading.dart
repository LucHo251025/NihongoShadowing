import 'package:flutter/material.dart';
import 'japanese_text.dart';

class VocabularyReading extends StatefulWidget {
  const VocabularyReading(
      {super.key,
      required this.items,
      required this.onRecord,
      required this.onListen,
      required this.onFinish,
      required this.quizNext,
      this.busy = false,
      this.audioPlaying = false});

  final List<Map> items;
  final Future<bool> Function(Map item) onRecord;
  final ValueChanged<String> onListen;
  final VoidCallback onFinish;
  final bool busy, audioPlaying, quizNext;

  @override
  State<VocabularyReading> createState() => _VocabularyReadingState();
}

class _VocabularyReadingState extends State<VocabularyReading> {
  int _index = 0;
  final Set<String> _recorded = {};
  bool _opening = false;

  Future<void> _record(Map item) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final recorded = await widget.onRecord(item);
      if (mounted && recorded) {
        setState(() => _recorded.add(item['item_id'].toString()));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = widget.busy || widget.audioPlaying || _opening;
    if (_index >= widget.items.length) {
      final skipped = widget.items.length - _recorded.length;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Icon(Icons.record_voice_over_rounded, size: 48, color: colors.primary),
        const SizedBox(height: 16),
        Text(widget.quizNext ? 'Sẵn sàng thử trí nhớ?' : 'Kết quả luyện đọc',
            textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 12),
        Text('Đã thu âm ${_recorded.length}/${widget.items.length} từ.',
            textAlign: TextAlign.center),
        if (skipped > 0)
          Text('Còn $skipped từ chưa thu âm. Bạn có thể luyện lại sau.',
              textAlign: TextAlign.center),
        const SizedBox(height: 24),
        FilledButton(
            onPressed: busy ? null : widget.onFinish,
            child: Text(widget.quizNext
                ? 'Bắt đầu trắc nghiệm · tối đa 15 câu'
                : 'Về bài học')),
        if (skipped > 0)
          TextButton(
              onPressed: busy ? null : () => setState(() => _index = 0),
              child: const Text('Luyện đọc lại các từ')),
      ]);
    }
    final item = widget.items[_index];
    final source = item['source'] as Map;
    final word = source['word'].toString();
    final recorded = _recorded.contains(item['item_id'].toString());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Luyện đọc từ vựng', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 8),
      const Text('Nghe mẫu, đọc thành tiếng rồi nghe lại giọng của bạn.'),
      const SizedBox(height: 16),
      Text(
          'Từ ${_index + 1}/${widget.items.length} · Đã thu âm ${_recorded.length} từ'),
      const SizedBox(height: 8),
      LinearProgressIndicator(
          value: _index / widget.items.length,
          borderRadius: BorderRadius.circular(8),
          minHeight: 6),
      Container(
        margin: const EdgeInsets.symmetric(vertical: 24),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(24)),
        child: Column(children: [
          JapaneseText(word,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 40, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Text('${source['reading'] ?? ''}',
              textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          if (item['translation_vi'] case final String meaning)
            Text(meaning, textAlign: TextAlign.center),
        ]),
      ),
      OutlinedButton.icon(
          onPressed: busy ? null : () => widget.onListen(word),
          icon: const Icon(Icons.volume_up_rounded),
          label: const Text('Nghe cách đọc')),
      const SizedBox(height: 10),
      FilledButton.icon(
          onPressed: busy ? null : () => _record(item),
          icon: const Icon(Icons.mic_rounded),
          label: Text(recorded ? 'Thu âm lại từ này' : 'Thu âm từ này')),
      if (recorded) ...[
        const SizedBox(height: 10),
        const Text('Đã luyện đọc từ này. Bạn có thể thu lại nếu muốn.'),
        FilledButton.tonal(
            onPressed: busy ? null : () => setState(() => _index++),
            child: Text(_index + 1 == widget.items.length
                ? 'Hoàn tất lượt luyện đọc'
                : 'Từ tiếp theo')),
      ] else
        TextButton(
            onPressed: busy ? null : () => setState(() => _index++),
            child: const Text('Chưa dùng được micro · Luyện từ này sau')),
      TextButton(
          onPressed: busy ? null : widget.onFinish,
          child: Text(
              widget.quizNext ? 'Luyện sau · Sang trắc nghiệm' : 'Về bài học')),
    ]);
  }
}
