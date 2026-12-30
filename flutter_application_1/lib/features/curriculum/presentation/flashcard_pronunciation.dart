import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/ai_limit_message.dart';
import 'package:flutter_application_1/core/network/auth_headers.dart';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';

Future<bool> showFlashcardPronunciation(
  BuildContext context, {
  required String word,
  required String reading,
  String? meaning,
  String? example,
  String? exampleMeaning,
}) async {
  return await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PronunciationDialog(
        word: word,
        reading: reading,
        meaning: meaning,
        example: example,
        exampleMeaning: exampleMeaning),
  ) ?? false;
}

class _PronunciationDialog extends StatefulWidget {
  const _PronunciationDialog(
      {required this.word,
      required this.reading,
      this.meaning,
      this.example,
      this.exampleMeaning});
  final String word;
  final String reading;
  final String? meaning;
  final String? example;
  final String? exampleMeaning;

  @override
  State<_PronunciationDialog> createState() => _PronunciationDialogState();
}

class _PronunciationDialogState extends State<_PronunciationDialog> {
  static const _sampleRate = 16000;
  static const _limit = Duration(seconds: 8);
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  final _speech = SpeechToText();
  final _samples = BytesBuilder(copy: false);
  StreamSubscription<Uint8List>? _stream;
  Timer? _timer;
  bool? _serverAssessment;
  bool _recording = false;
  bool _working = false;
  bool _loadingSample = false;
  bool _browserRecognition = false;
  String _heard = '';
  String? _message;
  Uint8List? _clip;
  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _checkService();
  }

  Future<void> _checkService() async {
    var available = false;
    try {
      final response = await http
          .get(
              Uri.parse('${ApiConfig.baseUrl}/evaluate/flashcard/capabilities'),
              headers: await learnerHeaders())
          .timeout(const Duration(seconds: 5));
      available = response.statusCode == 200 &&
          jsonDecode(response.body)['server_assessment'] == true;
    } catch (_) {
      // A browser may still offer word recognition when the API is offline.
    }
    if (mounted) setState(() => _serverAssessment = available);
  }

  Future<void> _start() async {
    if (_recording || _working) return;
    setState(() {
      _working = true;
      _message = null;
      _result = null;
      _clip = null;
      _heard = '';
      _browserRecognition = false;
    });
    try {
      await _player.stop();
      if (!await _recorder.hasPermission()) {
        if (mounted) {
          setState(() => _message = 'Hãy cấp quyền micro để thu âm.');
        }
        return;
      }
      if (!mounted) return;
      if (kIsWeb && _serverAssessment == false) {
        try {
          _browserRecognition = await _speech.initialize();
        } catch (_) {
          _browserRecognition = false;
        }
      }
      if (!mounted) return;
      _samples.clear();
      final stream = await _recorder.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: _sampleRate,
        numChannels: 1,
      ));
      if (!mounted) return;
      _stream = stream.listen((bytes) {
        if (_samples.length < _sampleRate * 2 * _limit.inSeconds) {
          _samples.add(bytes);
        }
      }, onError: (Object error) {
        if (mounted) {
          setState(() => _message = 'Micro bị gián đoạn. Hãy thu lại.');
        }
      });
      setState(() => _recording = true);
      _timer = Timer(_limit, _finish);
      if (_browserRecognition) {
        try {
          await _speech
              .listen(
                listenOptions: SpeechListenOptions(
                  localeId: 'ja-JP',
                  listenMode: ListenMode.confirmation,
                ),
                onResult: (result) {
                  if (mounted && result.recognizedWords.trim().isNotEmpty) {
                    _heard = result.recognizedWords.trim();
                  }
                },
              )
              .timeout(const Duration(seconds: 3));
        } catch (_) {
          unawaited(_speech.cancel().catchError((Object _) {}));
          _browserRecognition = false;
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Không mở được micro. Hãy thử lại.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _finish() async {
    if (!_recording) return;
    _timer?.cancel();
    setState(() {
      _recording = false;
      _working = true;
    });
    try {
      await _recorder.stop();
      await _stream?.cancel();
      _stream = null;
      if (_browserRecognition) {
        try {
          await _speech.stop();
          // Give the browser time to deliver the final recognition result.
          await Future<void>.delayed(const Duration(milliseconds: 550));
        } catch (_) {}
      }
      if (!mounted) return;
      final pcm = _samples.takeBytes();
      if (pcm.length < _sampleRate * 2 ~/ 5) {
        setState(() => _message = 'Bản thu quá ngắn. Hãy đọc lại cả từ.');
        return;
      }
      final clip = _wav(pcm);
      setState(() => _clip = clip);
      if (_serverAssessment == true) {
        final request = http.MultipartRequest(
            'POST', Uri.parse('${ApiConfig.baseUrl}/evaluate/flashcard'))
          ..headers.addAll(await learnerHeaders())
          ..fields['word'] = widget.word
          ..fields['reading'] = widget.reading
          ..files.add(http.MultipartFile.fromBytes('audio', clip,
              filename: 'flashcard.wav'));
        final response = await request
            .send()
            .then(http.Response.fromStream)
            .timeout(const Duration(seconds: 30));
        final result = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
        if (!mounted) return;
        if (response.statusCode != 200) {
          setState(() => _message = result['detail'] is String
              ? result['detail'] as String
              : 'Không chấm được bản thu. Hãy thử lại.');
        } else {
          setState(() => _result = Map<String, dynamic>.from(result));
        }
      } else if (_heard.isNotEmpty) {
        final heard = _normalize(_heard);
        setState(() => _result = {
              'status': 'recognition',
              'transcript': _heard,
              'matched': heard.isNotEmpty &&
                  (heard == _normalize(widget.word) ||
                      heard == _normalize(widget.reading)),
            });
      } else {
        setState(() => _message = _browserRecognition
            ? 'Trình duyệt chưa nhận ra từ. Hãy nghe lại bản thu rồi thử đọc rõ hơn.'
            : 'Đã thu âm. Thiết bị chưa có dịch vụ nhận diện để đánh giá bản thu.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Không xử lý được bản thu. Hãy thử lại.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  static String _normalize(String text) => String.fromCharCodes(text
      .replaceAll(RegExp(r'[\s。、！？!?.,・]'), '')
      .runes
      .map((char) => char >= 0x30A1 && char <= 0x30F6 ? char - 0x60 : char));

  static Uint8List _wav(Uint8List pcm) {
    final output = Uint8List(44 + pcm.length);
    final header = ByteData.sublistView(output);
    output.setRange(0, 4, 'RIFF'.codeUnits);
    header.setUint32(4, output.length - 8, Endian.little);
    output.setRange(8, 16, 'WAVEfmt '.codeUnits);
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, 1, Endian.little);
    header.setUint32(24, _sampleRate, Endian.little);
    header.setUint32(28, _sampleRate * 2, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    output.setRange(36, 40, 'data'.codeUnits);
    header.setUint32(40, pcm.length, Endian.little);
    output.setRange(44, output.length, pcm);
    return output;
  }

  Future<void> _listenBack() async {
    try {
      await _player.play(BytesSource(_clip!, mimeType: 'audio/wav'));
    } catch (_) {
      if (mounted) setState(() => _message = 'Không phát lại được bản thu.');
    }
  }

  Future<void> _listenToModel() async {
    setState(() => _loadingSample = true);
    try {
      final response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/tts/sample'),
            headers: await learnerHeaders(json: true),
            body: jsonEncode({
              'text': widget.reading.isEmpty ? widget.word : widget.reading,
              'speed': 0.8,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      final limit = aiLimitMessage(response);
      if (limit != null) {
        setState(() => _message = limit);
        return;
      }
      if (response.statusCode != 200) throw StateError('TTS unavailable');
      await _player
          .play(BytesSource(response.bodyBytes, mimeType: 'audio/mpeg'));
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Chưa phát được âm mẫu. Hãy thử lại.');
      }
    } finally {
      if (mounted) setState(() => _loadingSample = false);
    }
  }

  String _correctionText(Map correction) {
    final expected = correction['expected'];
    final heard = correction['heard'];
    final position = correction['position'];
    if (correction['kind'] == 'omission') {
      if (expected == 'cl') {
        return 'Có thể thiếu nhịp ngắt của っ. Ngắt nhẹ trước phụ âm tiếp theo.';
      }
      return 'AI có thể chưa nghe được âm /$expected/ ở vị trí $position. Đọc chậm và thử lại.';
    }
    if (correction['kind'] == 'insertion') {
      return position == 0
          ? 'AI nghe thêm âm /$heard/ ở đầu từ. Thử đọc lại chỉ từ trên thẻ.'
          : 'AI nghe thêm âm /$heard/ sau âm thứ $position. Thử đọc lại chỉ từ trên thẻ.';
    }
    const syllables = {
      'do': 'ど',
      'to': 'と',
      'da': 'だ',
      'ta': 'た',
      'de': 'で',
      'te': 'て',
      'ga': 'が',
      'ka': 'か',
      'go': 'ご',
      'ko': 'こ'
    };
    final next = correction['next_sound'];
    final targetKana = syllables['$expected$next'];
    final heardKana = syllables['$heard$next'];
    if (targetKana != null && heardKana != null && targetKana != heardKana) {
      return 'Trong từ này, đọc 「$targetKana」. AI nghe gần giống 「$heardKana」. Tập riêng 「$targetKana」 rồi ghép lại cả từ.';
    }
    return 'Âm thứ $position cần là /$expected/, AI nghe gần giống /$heard/. Nghe mẫu rồi đọc lại chậm hơn.';
  }

  List<Widget> _memoryTip() {
    const tips = {
      '台所|だいどころ':
          'Hình dung bàn bếp: 台 gợi cái bàn hoặc bệ, 所 là nơi chốn. Đọc だい・どころ khi nghĩ đến căn bếp của bạn.',
      '学生|がくせい':
          'Nhìn chữ 学 và liên tưởng đến việc học. Nhìn một chiếc cặp rồi thử tự nói 「学生です」.',
      'かばん|かばん':
          'Nhìn chiếc cặp của bạn và nói 「私のかばんです」. Đổi chiếc cặp trong đầu rồi lặp lại.',
      '本|ほん':
          'Cầm một quyển sách và nói 「これは本です」. Sau đó nhìn vật thật và thử gọi tên mà không nhìn thẻ.',
    };
    final authored = tips['${widget.word}|${widget.reading}'];
    final meaning = widget.meaning?.trim() ?? '';
    final example = widget.example?.trim() ?? '';
    final translation = widget.exampleMeaning?.trim() ?? '';
    return [
      const SizedBox(height: 10),
      const Text('Mẹo nhớ từ', style: TextStyle(fontWeight: FontWeight.bold)),
      Text(authored ??
          (meaning.isEmpty
              ? 'Che mặt tiếng Nhật của thẻ, nhìn nghĩa rồi tự gọi lại từ sau vài giây.'
              : 'Nghĩ đến “$meaning”. Che mặt tiếng Nhật rồi thử tự nói lại từ trong một tình huống bạn hay gặp.')),
      if (example.isNotEmpty) Text(example),
      if (example.isNotEmpty && translation.isNotEmpty) Text(translation),
    ];
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_stream?.cancel());
    unawaited(_recorder.dispose());
    unawaited(_player.dispose());
    if (_browserRecognition) unawaited(_speech.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final corrections =
        (result?['corrections'] as List? ?? []).whereType<Map>();
    return PopScope(
      canPop: !_recording && !_working,
      child: AlertDialog(
        title: const Text('Luyện phát âm'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.word,
                  style: Theme.of(context).textTheme.headlineMedium),
              if (widget.reading.isNotEmpty) Text(widget.reading),
              const SizedBox(height: 12),
              const Text(
                  'Đọc đúng một từ rồi bấm Dừng. Bản thu tối đa 8 giây.'),
              if (_recording && !_working) const Text('Đang thu âm…'),
              if (_working && !_recording) ...[
                const LinearProgressIndicator(),
                if (_clip != null && _serverAssessment == true)
                  const Text('AI đang chấm phát âm…'),
              ],
              if (_message != null) Text(_message!),
              if (result?['transcript'] case final String transcript)
                Text('Nhận diện được: $transcript'),
              if (result?['status'] == 'scored') ...[
                const SizedBox(height: 12),
                Text('Phát âm ${result!['accuracy']}%',
                    style: Theme.of(context).textTheme.headlineSmall),
                Text(result['matched'] == true
                    ? 'Âm đọc khớp với từ trên thẻ.'
                    : 'Có âm chưa khớp. Hãy nghe lại rồi thu âm lần nữa.'),
                if (result['source'] == 'local_phoneme_ai')
                  const Text('Điểm tham khảo dựa trên độ khớp của các âm.'),
                if (result['matched'] == true) ..._memoryTip(),
                if (result['matched'] != true) ...[
                  const SizedBox(height: 10),
                  const Text('Cách sửa',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  if (corrections.isEmpty)
                    Text(
                        'Nghe cách đọc mẫu ${widget.reading.isEmpty ? widget.word : widget.reading}, sau đó thu lại cả từ.'),
                  for (final correction in corrections.take(3))
                    Text(_correctionText(correction)),
                ],
              ],
              if (result?['status'] == 'recognition')
                Text(result!['matched'] == true
                    ? 'Nhận diện khớp với từ trên thẻ.'
                    : 'Từ nhận diện chưa khớp. Nghe lại bản thu rồi thử đọc lại.'),
              if (result?['status'] == 'recognition' &&
                  result?['matched'] == true)
                ..._memoryTip(),
              if (result?['status'] == 'no_speech')
                const Text(
                    'Chưa nghe rõ tiếng nói. Hãy thử lại ở nơi yên tĩnh.'),
              if (_clip != null)
                TextButton.icon(
                  onPressed: _working || _loadingSample ? null : _listenToModel,
                  icon: const Icon(Icons.volume_up_outlined),
                  label: Text(_loadingSample
                      ? 'Đang tải âm mẫu…'
                      : 'Nghe cách đọc mẫu'),
                ),
              if (_clip != null)
                TextButton.icon(
                  onPressed: _working || _loadingSample ? null : _listenBack,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Nghe lại bản thu'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed:
                _working || _recording ? null : () => Navigator.pop(context, _clip != null),
            child: Text(_clip == null ? 'Đóng' : 'Xong'),
          ),
          FilledButton.icon(
            onPressed: _working || _loadingSample || _serverAssessment == null
                ? null
                : _recording
                    ? _finish
                    : _start,
            icon: Icon(_recording ? Icons.stop : Icons.mic_none),
            label: Text(_recording ? 'Dừng và đánh giá' : 'Thu âm'),
          ),
        ],
      ),
    );
  }
}
