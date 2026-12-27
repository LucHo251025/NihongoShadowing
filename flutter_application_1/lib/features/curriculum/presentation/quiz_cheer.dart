import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/auth_headers.dart';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;
import 'package:flutter_application_1/core/utils/sample_audio_player.dart';

enum CheerKind { correct, incorrect }

class AnswerStreak {
  bool? _last;
  int _count = 0;

  CheerKind? add(bool correct) {
    _count = _last == correct ? _count + 1 : 1;
    _last = correct;
    if (_count % 5 != 0) return null;
    return correct ? CheerKind.correct : CheerKind.incorrect;
  }

  void reset() { _last = null; _count = 0; }
}

class QuizCheer extends StatefulWidget {
  const QuizCheer({super.key, required this.answered, required this.total, required this.kind});
  final int answered, total;
  final CheerKind kind;

  @override
  State<QuizCheer> createState() => _QuizCheerState();
}

class _QuizCheerState extends State<QuizCheer> {
  final _voice = FlutterTts();
  SampleAudioPlayer? _sample;
  bool _silent = false;
  int _playId = 0;
  (String, String) get _line {
    return widget.kind == CheerKind.correct
        ? ('すごい！この調子で続けよう！', 'Đúng liên tiếp rồi! Bạn làm tốt lắm, tiếp tục nhé!')
        : ('大丈夫。一緒に少しずつがんばろう！', 'Không sao đâu, mình cùng xem lại và thử từng câu nhé!');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(context,
          alignment: .12,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 280));
      _play();
    });
  }

  Future<void> _play() async {
    final id = ++_playId;
    final line = _line.$1;
    try {
      if (await _voice.isLanguageAvailable('ja-JP') == true) {
        if (!mounted || id != _playId) return;
        await _voice.setLanguage('ja-JP');
        if (!mounted || id != _playId) return;
        if (await _voice.speak(line) != 0) return;
      }
    } catch (_) {
      // The browser may not have a Japanese voice installed.
    }
    if (!mounted || id != _playId) return;
    try {
      final response = await http
          .post(Uri.parse('${ApiConfig.baseUrl}/tts/sample'),
              headers: await learnerHeaders(json: true),
              body: jsonEncode(
                  {'text': line, 'speed': .9, 'voice_gender': 'female'}))
          .timeout(const Duration(seconds: 8));
      if (!mounted || id != _playId) return;
      if (response.statusCode == 200) {
        _sample ??= createSampleAudioPlayer();
        await _sample!.play(response.bodyBytes, onComplete: () {});
        return;
      }
    } catch (_) {
      // Captions remain available when audio is offline.
    }
    if (mounted && id == _playId) setState(() => _silent = true);
  }

  Future<void> _stopVoice() async {
    try {
      await _voice.stop();
    } catch (_) {
      // Speech synthesis is optional.
    }
  }

  @override
  void dispose() {
    _playId++;
    unawaited(_stopVoice());
    _sample?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 18),
          decoration: BoxDecoration(
            color: const Color(0xfffff3df),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xfff5d7af)),
          ),
          child: LayoutBuilder(builder: (context, box) {
            final compact = box.maxWidth < 350;
            final cat = TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 1900),
              builder: (context, t, child) => Transform.translate(
                offset: Offset(0, -5 * math.sin(t * 4 * math.pi).abs()),
                child: CustomPaint(
                  size: Size.square(compact ? 94 : 120),
                  painter: _LuckyCat(t),
                ),
              ),
            );
            final message = Column(
              crossAxisAlignment: compact
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                Text('Mochi  ·  ${widget.answered}/${widget.total} câu',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(color: colors.primary)),
                const SizedBox(height: 6),
                Text(_line.$1,
                    textAlign: compact ? TextAlign.center : TextAlign.start,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(_line.$2,
                    textAlign: compact ? TextAlign.center : TextAlign.start),
                if (_silent)
                  Text('Chưa phát được âm thanh.',
                      style: theme.textTheme.bodySmall),
              ],
            );
            final replay = IconButton(
              tooltip: 'Nghe lại lời cổ vũ',
              icon: Icon(Icons.volume_up_rounded, color: colors.primary),
              onPressed: () async {
                _playId++;
                setState(() => _silent = false);
                await _stopVoice();
                await _sample?.stop();
                if (mounted) await _play();
              },
            );
            if (compact) return Column(children: [cat, message, replay]);
            return Row(children: [
              cat,
              const SizedBox(width: 12),
              Expanded(child: message),
              replay
            ]);
          }),
        ));
  }
}

// A calico maneki-neko with a swinging raised paw and a gold bell.
class _LuckyCat extends CustomPainter {
  const _LuckyCat(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120);
    const ink = Color(0xff553331),
        cream = Color(0xfffffdf5),
        pink = Color(0xffffa0a5),
        gold = Color(0xffffbf41);
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void shape(Path path, Color color, {bool outline = true}) {
      canvas.drawPath(path, Paint()..color = color);
      if (outline) canvas.drawPath(path, pen);
    }

    void oval(double x, double y, double w, double h, Color fill,
            {bool outline = true}) =>
        shape(
            Path()
              ..addOval(
                  Rect.fromCenter(center: Offset(x, y), width: w, height: h)),
            fill,
            outline: outline);
    void line(double x, double y, double x2, double y2) =>
        canvas.drawLine(Offset(x, y), Offset(x2, y2), pen);
    oval(57, 109, 87, 11, const Color(0x24b25536), outline: false);
    oval(56, 84, 64, 49, cream);
    oval(36, 103, 25, 13, cream);
    oval(74, 103, 25, 13, cream);
    canvas.save();
    canvas.translate(83, 86);
    canvas.rotate(.22 + .22 * math.sin(6 * math.pi * t));
    shape(
        Path()
          ..moveTo(-8, 3)
          ..quadraticBezierTo(-12, -9, -9, -36)
          ..cubicTo(-10, -54, 13, -54, 12, -35)
          ..quadraticBezierTo(15, 1, 3, 5),
        cream);
    oval(2, -32, 10, 8, pink, outline: false);
    for (final x in [-4.0, 2.0, 8.0]) {
      oval(x, -39, 3.5, 4.5, pink, outline: false);
    }
    canvas.restore();
    shape(
        Path()
          ..moveTo(23, 38)
          ..lineTo(23, 15)
          ..quadraticBezierTo(24, 9, 31, 13)
          ..lineTo(46, 22)
          ..quadraticBezierTo(55, 20, 65, 22)
          ..lineTo(81, 12)
          ..quadraticBezierTo(87, 9, 87, 17)
          ..lineTo(87, 38)
          ..cubicTo(101, 69, 77, 76, 55, 76)
          ..cubicTo(28, 76, 10, 66, 23, 38)
          ..close(),
        cream);
    shape(
        Path()
          ..moveTo(25, 35)
          ..lineTo(25, 15)
          ..lineTo(43, 24)
          ..quadraticBezierTo(38, 34, 25, 35),
        const Color(0xffffaa4f),
        outline: false);
    shape(
        Path()
          ..moveTo(66, 24)
          ..lineTo(85, 14)
          ..lineTo(85, 36)
          ..quadraticBezierTo(71, 36, 66, 24),
        const Color(0xff615052),
        outline: false);
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(55, 0);
      canvas.scale(side, 1);
      shape(
          Path()
            ..moveTo(20, 25)
            ..lineTo(27, 20)
            ..lineTo(27, 30),
          pink,
          outline: false);
      oval(22, 57, 11, 6, pink, outline: false);
      canvas.drawPath(
          Path()
            ..moveTo(8, 48)
            ..quadraticBezierTo(14, 39, 20, 48),
          pen);
      line(29, 50, 38, 48);
      line(29, 56, 38, 59);
      canvas.drawPath(
          Path()
            ..moveTo(0, 53)
            ..quadraticBezierTo(4, 61, 8, 55),
          pen);
      canvas.restore();
    }
    oval(55, 52, 6, 4, ink, outline: false);
    shape(
        Path()
          ..addRRect(RRect.fromRectAndRadius(
              const Rect.fromLTWH(31, 72, 49, 8), const Radius.circular(5))),
        const Color(0xffed485b));
    oval(55, 84, 16, 16, gold);
    line(50, 83, 60, 83);
    line(55, 85, 55, 88);
    oval(38, 87, 16, 19, cream);
    for (final point in const [
      Offset(11, 31),
      Offset(104, 18),
      Offset(101, 93)
    ]) {
      canvas.save();
      canvas.translate(point.dx, point.dy);
      canvas.scale(.85 + .14 * math.cos(6 * math.pi * t));
      shape(
          Path()
            ..moveTo(0, -8)
            ..lineTo(2, -2)
            ..lineTo(7, 0)
            ..lineTo(2, 2)
            ..lineTo(0, 8)
            ..lineTo(-2, 2)
            ..lineTo(-7, 0)
            ..lineTo(-2, -2)
            ..close(),
          const Color(0xfff5a721),
          outline: false);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_LuckyCat oldDelegate) => t != oldDelegate.t;
}
