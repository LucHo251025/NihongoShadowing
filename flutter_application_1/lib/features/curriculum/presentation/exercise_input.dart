import 'dart:convert';

import 'package:flutter/material.dart';
import 'japanese_text.dart';

class ExerciseInput extends StatelessWidget {
  const ExerciseInput({
    super.key,
    required this.question,
    required this.controller,
    required this.enabled,
    required this.onChanged,
    required this.onSubmit,
  });

  final Map<String, dynamic> question;
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;

  static List<String> orderOf(String answer) {
    try {
      final value = jsonDecode(answer);
      return value is List && value.every((item) => item is String)
          ? value.cast<String>()
          : [];
    } on FormatException {
      return [];
    }
  }

  static bool ready(Map<String, dynamic> question, String answer) {
    final options = (question['options'] as List?) ?? [];
    if (question['type'] == 'passage_cloze') {
      final blanks = (question['blanks'] as List).cast<Map>();
      final selected = orderOf(answer);
      return selected.length == blanks.length &&
          blanks.indexed.every((entry) => (entry.$2['options'] as List)
              .any((option) => option['id'] == selected[entry.$1]));
    }
    if (question['type'] == 'star_order') {
      final order = orderOf(answer);
      final ids = options.map((option) => option['id']).toSet();
      return order.length == ids.length &&
          order.toSet().length == ids.length &&
          order.every(ids.contains);
    }
    if (options.isNotEmpty) {
      return options.any((option) => option['id'] == answer);
    }
    return answer.trim().isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final options = (question['options'] as List?) ?? [];
    if (question['type'] == 'passage_cloze') {
      final blanks = (question['blanks'] as List).cast<Map>();
      final selected = orderOf(controller.text);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (index, blank) in blanks.indexed) ...[
          Text('Chỗ trống ${index + 1}',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final (position, option) in (blank['options'] as List).indexed)
            _choice(context, position, option,
                selection: index < selected.length ? selected[index] : '',
                onSelect: (id) {
              final answers = List.generate(
                  blanks.length, (i) => i < selected.length ? selected[i] : '');
              answers[index] = id;
              onChanged(jsonEncode(answers));
            }),
        ],
      ]);
    }
    if (question['type'] == 'star_order') {
      return _star(context, options);
    }
    if (options.isNotEmpty) {
      return Column(children: [
        for (final (position, option) in options.indexed)
          _choice(context, position, option),
      ]);
    }
    return TextField(
      controller: controller,
      enabled: enabled,
      style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: 'Câu trả lời của bạn',
        filled: true,
        fillColor: Theme.of(context).colorScheme.surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
      textInputAction: TextInputAction.done,
      onChanged: onChanged,
      onSubmitted: (_) => onSubmit(),
    );
  }

  Widget _choice(BuildContext context, int position, dynamic option,
      {String? selection, ValueChanged<String>? onSelect}) {
    final colors = Theme.of(context).colorScheme;
    final selected = (selection ?? controller.text) == option['id'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected ? colors.primaryContainer : colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
                color: selected ? colors.primary : colors.outlineVariant,
                width: selected ? 2.5 : 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled
                ? () => (onSelect ?? onChanged)(option['id'] as String)
                : null,
            child: Container(
              constraints: const BoxConstraints(minHeight: 76),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor:
                      selected ? colors.primary : colors.surfaceContainerLow,
                  foregroundColor:
                      selected ? colors.onPrimary : colors.onSurfaceVariant,
                  child: Text(String.fromCharCode(65 + position),
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: JapaneseText(
                      option['text'] as String,
                      softWrap: false,
                      style:
                          Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                height: 1.5,
                                color: selected
                                    ? colors.onPrimaryContainer
                                    : colors.onSurface,
                              ),
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle_rounded, color: colors.primary),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _star(BuildContext context, List<dynamic> options) {
    final colors = Theme.of(context).colorScheme;
    final order = orderOf(controller.text);
    final labels = {for (final option in options) option['id']: option['text']};
    final star = question['star_index'] as int;
    void setOrder(List<String> ids) => onChanged(jsonEncode(ids));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if ((question['prefix'] as String?)?.isNotEmpty == true)
          JapaneseText(question['prefix'] as String,
              style: Theme.of(context).textTheme.titleLarge),
        LayoutBuilder(
            builder: (context, constraints) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var index = 0; index < options.length; index++)
                      Expanded(
                          child: Padding(
                        padding: EdgeInsets.only(
                            right: index == options.length - 1 ? 0 : 8),
                        child: Column(children: [
                          Icon(
                              index == star
                                  ? Icons.star_rounded
                                  : Icons.remove_rounded,
                              color: index == star
                                  ? colors.tertiary
                                  : colors.outlineVariant,
                              size: 22),
                          const SizedBox(height: 4),
                          OutlinedButton(
                            onPressed: enabled && index < order.length
                                ? () {
                                    final next = [...order]..removeAt(index);
                                    setOrder(next);
                                  }
                                : null,
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 12),
                              minimumSize: const Size.fromHeight(55),
                              foregroundColor: colors.onSurface,
                              disabledForegroundColor: colors.onSurfaceVariant,
                              backgroundColor: index == star
                                  ? colors.primaryContainer
                                  : colors.surface,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: JapaneseText(
                                index < order.length
                                    ? '${labels[order[index]]}'
                                    : '＿',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: index == star
                                        ? colors.onPrimaryContainer
                                        : colors.onSurface)),
                          ),
                        ]),
                      )),
                  ],
                )),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: JapaneseText('${question['suffix'] ?? ''}',
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleLarge),
        ),
        const Text(
            'Chạm các mảnh theo thứ tự. Chạm lại ô đã điền để bỏ mảnh đó.'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final option in options)
              OutlinedButton(
                onPressed: enabled && !order.contains(option['id'])
                    ? () => setOrder([...order, option['id'] as String])
                    : null,
                // Tall enough for the reading above the kanji to clear the border.
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(56, 60),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: JapaneseText(option['text'] as String,
                    style: const TextStyle(fontSize: 20)),
              ),
          ],
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: enabled && order.isNotEmpty ? () => setOrder([]) : null,
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Xếp lại'),
          ),
        ),
      ],
    );
  }
}
