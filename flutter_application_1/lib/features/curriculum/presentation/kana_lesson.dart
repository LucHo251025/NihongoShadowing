import 'package:flutter/material.dart';

class KanaLesson extends StatefulWidget {
  const KanaLesson({super.key, required this.unit, required this.onComplete,
    required this.onSpeak, this.busy = false});
  final Map unit;
  final VoidCallback? onComplete;
  final ValueChanged<String> onSpeak;
  final bool busy;

  @override
  State<KanaLesson> createState() => _KanaLessonState();
}

class _KanaLessonState extends State<KanaLesson> {
  String _section = 'Hiragana';

  Widget _row(List chars, List romaji) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < chars.length; i++)
          SizedBox(width: 78, child: Material(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: widget.busy ? null : () => widget.onSpeak('${chars[i]}'),
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(children: [
                  Text('${chars[i]}', style: const TextStyle(fontSize: 28)),
                  Text('${romaji[i]}', style: const TextStyle(fontSize: 16)),
                  const Icon(Icons.volume_up_outlined, size: 14),
                ])),
            ),
          )),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final unit = widget.unit;
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.outlineVariant)),
      child: Padding(padding: const EdgeInsets.all(22), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Những bước đầu với tiếng Nhật', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          const Text('Mỗi lần học 1–2 hàng. Đọc to, viết lại rồi ôn trước khi học hàng mới. Chạm vào chữ để nghe mẫu; phiên âm giúp làm quen, hãy tập đọc trực tiếp kana.'),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final section in ['Hiragana', 'Katakana', 'Âm mở rộng', 'Quy tắc'])
              ChoiceChip(label: Text(section), selected: _section == section,
                onSelected: (_) => setState(() => _section = section)),
          ]),
          const SizedBox(height: 18),
          if (_section == 'Hiragana' || _section == 'Katakana') ...[
            Text('$_section · 46 chữ cơ bản', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            for (final group in unit['kana_groups'] as List)
              if (group['script'] == _section)
                _row(group['characters'] as List, group['romaji'] as List),
          ],
          if (_section == 'Âm mở rộng') ...[
            const Text('Mỗi ô ghép Hiragana / Katakana cùng cách đọc.'),
            const SizedBox(height: 12),
            for (final group in unit['kana_extras'] as List) ...[
              Text('${group['section']}', style: theme.textTheme.labelLarge),
              _row(group['hiragana'] as List, group['romaji'] as List),
              _row(group['katakana'] as List, group['romaji'] as List),
            ],
          ],
          if (_section == 'Quy tắc')
            for (final rule in unit['kana_rules'] as List) ...[
              Text('${rule['title']}', style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text('${rule['text']}'),
              const SizedBox(height: 18),
            ],
          const SizedBox(height: 14),
          Text('${unit['assessment_note_vi']}'),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: widget.busy ? null : widget.onComplete,
            icon: const Icon(Icons.arrow_forward_rounded),
            label: const Text('Luyện nhận diện chữ')),
        ],
      )),
    );
  }
}
