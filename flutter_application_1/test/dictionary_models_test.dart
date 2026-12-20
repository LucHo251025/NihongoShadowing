import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/dictionary/models/dictionary_models.dart';

DictionaryEntry _entry(List<String> jlpt) => DictionaryEntry.fromJson({
      'word': '勉強',
      'reading': 'べんきょう',
      'jlpt': jlpt,
    });

void main() {
  test('JLPT label shows the easiest level whatever order Jisho uses', () {
    expect(_entry(['jlpt-n3', 'jlpt-n5']).jlptLabel, 'N5');
    expect(_entry(['jlpt-n5', 'jlpt-n3']).jlptLabel, 'N5');
    expect(_entry(['jlpt-n1']).jlptLabel, 'N1');
  });

  test('JLPT label is empty when Jisho gives no usable level', () {
    expect(_entry([]).jlptLabel, '');
    expect(_entry(['unknown']).jlptLabel, '');
  });
}
