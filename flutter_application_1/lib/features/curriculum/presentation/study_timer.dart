import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import '../services/curriculum_api.dart';

/// Reports the time a learner spends studying below it. A null [api] reports nothing.
class StudyTimer extends StatefulWidget {
  final StudyTimeApi? api;
  final Widget child;
  const StudyTimer({super.key, required this.api, required this.child});
  @override
  State<StudyTimer> createState() => _StudyTimerState();
}

class _StudyTimerState extends State<StudyTimer> with WidgetsBindingObserver {
  Timer? _timer;
  DateTime _lastTick = DateTime.now();
  DateTime _lastInteraction = DateTime.now();
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _flush());
  }

  void _interact() {
    final now = DateTime.now();
    if (now.difference(_lastInteraction) >= const Duration(seconds: 60)) {
      _flush();
      _lastTick = now;
    }
    _lastInteraction = now;
  }

  void _flush() {
    final now = DateTime.now();
    final deadline = _lastInteraction.add(const Duration(seconds: 60));
    final end = now.isBefore(deadline) ? now : deadline;
    final seconds = _foreground ? end.difference(_lastTick).inSeconds.clamp(0, 30) : 0;
    _lastTick = now;
    final api = widget.api;
    if (seconds == 0 || api == null) return;
    final random = Random.secure();
    final eventId = '${now.microsecondsSinceEpoch}-${List.generate(12, (_) => random.nextInt(16).toRadixString(16)).join()}';
    api.recordStudyTime(eventId, seconds).catchError((Object error) {
      debugPrint('[Curriculum] Không lưu được thời gian học: $error');
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _flush();
      _foreground = false;
    } else {
      _foreground = true;
      _lastTick = DateTime.now();
      _lastInteraction = _lastTick;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _flush();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _interact(),
    onPointerMove: (_) => _interact(),
    onPointerSignal: (_) => _interact(),
    child: Focus(onKeyEvent: (node, event) { _interact(); return KeyEventResult.ignored; }, child: widget.child),
  );
}
