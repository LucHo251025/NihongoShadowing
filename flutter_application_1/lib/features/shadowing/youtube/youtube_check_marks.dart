import 'package:flutter/material.dart';

/// A stretch of a sentence, and whether it was read as the subtitle says.
typedef TextMark = ({String text, bool correct});

typedef CheckMarks = ({List<TextMark> reference, List<TextMark> recognized});

/// Null when the server sent no usable marks, so the plain text is shown.
CheckMarks? checkMarksFromJson(Map<String, dynamic> data) {
  List<TextMark>? read(Object? value) {
    if (value is! List || value.isEmpty) return null;
    final marks = <TextMark>[];
    for (final item in value) {
      if (item
          case {'text': final String text, 'correct': final bool correct}) {
        marks.add((text: text, correct: correct));
      } else {
        return null;
      }
    }
    return marks;
  }

  final reference = read(data['reference_marks']);
  final recognized = read(data['recognized_marks']);
  return reference == null || recognized == null
      ? null
      : (reference: reference, recognized: recognized);
}

/// The subtitle and what was heard, with the differences in red.
class YoutubeCheckMarksView extends StatelessWidget {
  const YoutubeCheckMarksView({super.key, required this.marks});

  final CheckMarks marks;

  @override
  Widget build(BuildContext context) {
    final missed = marks.reference.any((mark) => !mark.correct);
    final added = marks.recognized.any((mark) => !mark.correct);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Sentence(label: 'Câu gốc', marks: marks.reference),
        const SizedBox(height: 8),
        _Sentence(label: 'Máy nghe được', marks: marks.recognized),
        const SizedBox(height: 8),
        Text(
          missed
              ? 'Chỗ gạch chân màu đỏ là chỗ đọc khác câu gốc.'
              : added
                  ? 'Bạn đọc đủ câu, nhưng có thêm chỗ gạch chân màu đỏ.'
                  : 'Bạn đọc khớp cả câu.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _Sentence extends StatelessWidget {
  const _Sentence({required this.label, required this.marks});

  final String label;
  final List<TextMark> marks;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final right = dark ? const Color(0xFF6EE7B7) : const Color(0xFF047857);
    final wrong = dark ? const Color(0xFFFDA4AF) : const Color(0xFFB91C1C);
    return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: .05),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            Text.rich(
              TextSpan(children: [
                for (final mark in marks)
                  TextSpan(
                    text: mark.text,
                    style: mark.correct
                        ? TextStyle(color: right)
                        : TextStyle(
                            color: wrong,
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.underline,
                            decorationColor: wrong,
                          ),
                  ),
              ]),
              style: const TextStyle(fontSize: 18, height: 1.5),
            ),
          ],
        ));
  }
}
