import 'package:flutter/material.dart';

/// Server annotations already apply the course/vocabulary-level rule.
class FuriganaScope extends InheritedWidget {
  const FuriganaScope({super.key, required this.texts, required super.child});
  final Map<String, dynamic> texts;

  static Map<String, dynamic> collect(dynamic value) {
    final texts = <String, dynamic>{};
    void visit(dynamic data) {
      if (data is Map) {
        final annotations = data['furigana'];
        if (annotations is Map && annotations['texts'] is Map) {
          texts.addAll(Map<String, dynamic>.from(annotations['texts']));
        }
        for (final entry in data.entries) {
          if (entry.key != 'furigana') visit(entry.value);
        }
      } else if (data is List) {
        for (final item in data) {
          visit(item);
        }
      }
    }

    visit(value);
    return texts;
  }

  static List<dynamic>? partsOf(BuildContext context, String text) {
    final texts =
        context.dependOnInheritedWidgetOfExactType<FuriganaScope>()?.texts;
    if (texts == null || texts.isEmpty) return null;
    if (texts[text] is List) return texts[text] as List;
    // Allow UI labels such as "Đáp án: " without changing the annotated text.
    final parts = <dynamic>[];
    var offset = 0;
    while (offset < text.length) {
      String? match;
      var start = text.length;
      for (final key in texts.keys) {
        if (key.isEmpty) continue;
        final index = text.indexOf(key, offset);
        if (index >= 0 &&
            (index < start ||
                (index == start && key.length > (match?.length ?? 0)))) {
          start = index;
          match = key;
        }
      }
      if (match == null) {
        parts.add({'text': text.substring(offset)});
        break;
      }
      if (start > offset) parts.add({'text': text.substring(offset, start)});
      parts.addAll(texts[match] as List);
      offset = start + match.length;
    }
    return parts;
  }

  @override
  bool updateShouldNotify(FuriganaScope oldWidget) => texts != oldWidget.texts;
}

class JapaneseText extends StatelessWidget {
  const JapaneseText(this.text,
      {super.key, this.style, this.textAlign, this.softWrap = true});
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final bool softWrap;

  @override
  Widget build(BuildContext context) {
    final parts = FuriganaScope.partsOf(context, text);
    if (parts == null || !parts.any((p) => p['reading'] != null)) {
      return Text(text, style: style, textAlign: textAlign, softWrap: softWrap);
    }
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    final readingStyle = resolved.copyWith(
        fontSize: (resolved.fontSize ?? 14) * .46,
        fontWeight: FontWeight.w500,
        height: 1.1,
        letterSpacing: 0);
    Widget ruby(Map part) {
      // Measure the actual rendered paragraphs during layout. A TextPainter
      // measured during build becomes stale when web fallback fonts load.
      // Keep each ruby word intact; the outer paragraph wraps between words.
      // Only the main word contributes a baseline. The reading's baseline
      // must not be used to align this inline widget with the sentence.
      // WidgetSpan scales the whole child, so do not scale its text again.
      return MediaQuery.withNoTextScaling(
          child: IntrinsicWidth(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
        IgnoreBaseline(
            child: Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(part['reading'] as String,
                    style: readingStyle,
                    softWrap: false,
                    textAlign: TextAlign.center))),
        Text(part['text'] as String,
            style: resolved, softWrap: false, textAlign: TextAlign.center),
      ])));
    }

    return Text.rich(
        TextSpan(children: [
          for (final part in parts)
            if (part['reading'] != null)
              WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: ruby(part as Map))
            else
              TextSpan(text: part['text'] as String),
        ]),
        style: resolved,
        textAlign: textAlign,
        softWrap: softWrap,
        semanticsLabel: text);
  }
}
