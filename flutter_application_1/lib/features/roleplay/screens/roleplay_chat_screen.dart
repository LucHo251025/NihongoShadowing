import 'dart:ui' show FontFeature;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../widgets/chat_bubble.dart';
import '../widgets/roleplay_mic_button.dart';
import '../widgets/grammar_feedback_box.dart';
import '../widgets/suggestion_tray.dart';
import '../roleplay_service.dart';
import '../roleplay_theme.dart';
import 'roleplay_history_screen.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/sample_audio_player.dart';

class RoleplayChatScreen extends StatefulWidget {
  final String title;
  final String description;
  final String mode;
  final String conversationStyle;
  final RoleplayService? roleplayService;
  final SampleAudioPlayer Function()? createVoicePlayer;
  final String? scenarioTitle;
  final String? learnerRole;
  final String? partnerRole;
  final String? coverAsset;
  final String? avatarAsset;
  final String? openingLine;
  final List<(String, String, String)> reviewWords;

  const RoleplayChatScreen({
    super.key,
    required this.title,
    required this.description,
    required this.mode,
    this.conversationStyle = 'learning',
    this.roleplayService,
    this.createVoicePlayer,
    this.scenarioTitle,
    this.learnerRole,
    this.partnerRole,
    this.coverAsset,
    this.avatarAsset,
    this.openingLine,
    this.reviewWords = const [],
  });

  @override
  State<RoleplayChatScreen> createState() => _RoleplayChatScreenState();
}

class _RoleplayChatScreenState extends State<RoleplayChatScreen> {
  late final RoleplayService _apiService =
      widget.roleplayService ?? RoleplayService();
  int? _sessionId;
  bool _isLoading = false;
  static const _noSpeechMessage =
      'Không nhận diện được lời nói. Hãy thử lại hoặc nhập bằng bàn phím.';
  String? _requestError;
  DateTime? _rateLimitUntil;
  Timer? _cooldownTimer;

  final List<Widget> _chatItems = [];
  List<({String text, String? translation})> _suggestions = const [];
  bool _suggestionsOpen = false;
  GlobalKey _lastReplyKey = GlobalKey();
  Orientation? _orientation;
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isSpeechInitialized = false;
  bool _isRecording = false;
  String _currentVoiceText = '';
  String _textBeforeCurrentSegment = '';
  final Stopwatch _sessionClock = Stopwatch();
  final Stopwatch _recordingClock = Stopwatch();
  Timer? _recordingTicker;
  double _soundLevel = 0;
  SampleAudioPlayer? _aiPlayer;
  Completer<void>? _aiPlayback;
  String? _playbackError;
  bool _aiStopping = false;
  bool get _aiSpeaking => _aiPlayback != null || _aiStopping;
  bool _stoppingMic = false;
  bool _micStarting = false;
  Timer? _micStartTimeout;
  int _micAttempt = 0;
  Completer<void>? _finalRecognition;

  String get _scenarioContext => widget.learnerRole == null
      ? widget.description
      : '${widget.description} Người học đóng vai ${widget.learnerRole}. '
          'AI đóng vai ${widget.partnerRole} (${widget.title}). '
          'Lời mở đầu của AI: ${widget.openingLine}';

  @override
  void initState() {
    super.initState();
    _initializeChat();
  }

  Future<bool> _initSpeech() => _speech.initialize(
        onStatus: (status) {
          if (!mounted || !_isRecording) return;
          if (status == 'listening') {
            _micStartTimeout?.cancel();
          } else if (status == 'done' && !_stoppingMic) {
            unawaited(_stopListening());
          }
        },
        onError: (_) {
          if (!mounted || !_isRecording || _stoppingMic) return;
          _finishMicState();
          _showMicError(
            _currentVoiceText.isEmpty
                ? _noSpeechMessage
                : 'Micro đã dừng. Bạn có thể sửa câu đã nhận diện trước khi gửi.',
          );
        },
      );

  void _finishMicState() {
    _micAttempt++;
    _micStartTimeout?.cancel();
    _recordingClock.stop();
    _recordingTicker?.cancel();
    if (mounted) setState(() => _isRecording = false);
  }

  void _showMicError(String message) {
    if (!mounted) return;
    setState(() => _requestError = message);
  }

  Future<void> _initializeChat() async {
    setState(() {
      _isLoading = true;
      _requestError = null;
    });
    try {
      final scenarioId = await _apiService.getOrCreateScenario(
          widget.scenarioTitle ?? widget.title, _scenarioContext);
      final sessionId =
          await _apiService.createSession(scenarioId, widget.mode);

      if (!mounted) return;

      setState(() {
        _sessionId = sessionId;
        _sessionClock.start();
        _isLoading = false;
        _addMessage(
          widget.openingLine ??
              'Sensei: Xin chào! Bối cảnh đã sẵn sàng. Mời bạn bắt đầu hội thoại.',
          false,
          canListen: widget.openingLine != null,
        );
      });
      if (widget.openingLine != null) {
        unawaited(_playAiVoice(widget.openingLine!));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _requestError = e is RoleplayRequestException && e.statusCode == 401
            ? 'Vui lòng đăng nhập lại để luyện hội thoại.'
            : 'Không thể tạo phiên hội thoại. Kiểm tra kết nối rồi thử lại.';
      });
    }
  }

  Future<void> _playAiVoice(String text) async {
    if (_aiSpeaking || _isRecording || _micStarting || text.trim().isEmpty)
      return;
    final playback = Completer<void>();
    setState(() {
      _aiPlayback = playback;
      _playbackError = null;
    });
    try {
      final bytes = await RoleplayService.fetchVoice(text);
      if (!mounted || _aiPlayback != playback) return;
      final player =
          _aiPlayer ??= (widget.createVoicePlayer ?? createSampleAudioPlayer)();
      await player.play(bytes, onComplete: () {
        if (!playback.isCompleted) playback.complete();
      }).timeout(const Duration(seconds: 8));
      await playback.future.timeout(const Duration(seconds: 35));
    } catch (error) {
      if (!mounted || _aiPlayback != playback) return;
      final limit =
          error is RoleplayRequestException ? error.limitMessage : null;
      setState(() => _playbackError = limit ??
          'Không phát được giọng của ${widget.title}. Bạn có thể bấm Nghe lại.');
      await _stopAiAudio();
    } finally {
      if (mounted && _aiPlayback == playback) {
        setState(() => _aiPlayback = null);
      }
    }
  }

  Future<void> _stopAiAudio() async {
    try {
      await _aiPlayer?.stop().timeout(const Duration(seconds: 2));
    } catch (error) {
      debugPrint('Could not stop AI playback: $error');
    }
  }

  Future<void> _skipAiVoice() async {
    final playback = _aiPlayback;
    if (playback == null) return;
    // Detach the current turn before stopping so a pending download cannot start it.
    setState(() {
      _aiPlayback = null;
      _aiStopping = true;
    });
    if (!playback.isCompleted) playback.complete();
    await _stopAiAudio();
    if (mounted) setState(() => _aiStopping = false);
  }

  void _showReply(Map<String, dynamic> response) {
    if (widget.conversationStyle == 'learning' &&
        response['grammar_correction'] is Map<String, dynamic>) {
      _addGrammarFeedback(
          response['grammar_correction'] as Map<String, dynamic>);
    }
    _addMessage(
      response['ai_reply'] as String,
      false,
      canListen: true,
      reading: response['reading'] as String?,
      translation: response['reply_translation'] as String?,
    );
    final suggestions = (response['suggestions'] as List<dynamic>? ?? [])
        .whereType<String>()
        .toList();
    if (widget.conversationStyle == 'learning' && suggestions.isNotEmpty) {
      final translations =
          (response['suggestion_translations'] as List<dynamic>? ?? [])
              .whereType<String>()
              .toList();
      final translated = translations.length == suggestions.length;
      setState(() => _suggestions = [
            for (final (index, text) in suggestions.indexed)
              (text: text, translation: translated ? translations[index] : null),
          ]);
    }
  }

  String? get _chosenSuggestion => _suggestions
      .map((suggestion) => suggestion.text)
      .where((text) => text == _textController.text)
      .firstOrNull;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final orientation = MediaQuery.orientationOf(context);
    final rotated = _orientation != null && _orientation != orientation;
    _orientation = orientation;
    if (rotated && _suggestionsOpen) _showLastReply();
  }

  void _setSuggestionsOpen(bool open) {
    if (open) FocusScope.of(context).unfocus();
    setState(() => _suggestionsOpen = open);
    if (open) _showLastReply();
  }

  /// Keeps the question readable above the open suggestions. On a tall screen
  /// this is the same as scrolling to the bottom.
  void _showLastReply() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final reply = _lastReplyKey.currentContext;
      if (!mounted || reply == null) return;
      unawaited(Scrollable.ensureVisible(reply,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut));
    });
  }

  /// Fills the answer box only, so the learner can read or edit before sending.
  void _chooseSuggestion(String text) {
    _textController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _setSuggestionsOpen(false);
  }

  int get _remainingCooldownSeconds {
    final until = _rateLimitUntil;
    if (until == null) return 0;

    final remaining = until.difference(DateTime.now()).inMilliseconds;
    return remaining > 0 ? (remaining + 999) ~/ 1000 : 0;
  }

  bool get _isRateLimited => _remainingCooldownSeconds > 0;

  void _startCooldown(int seconds) {
    if (seconds <= 0) return;

    _cooldownTimer?.cancel();
    setState(() {
      _rateLimitUntil = DateTime.now().add(Duration(seconds: seconds));
    });

    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_remainingCooldownSeconds <= 0) {
        timer.cancel();
        setState(() {
          _rateLimitUntil = null;
        });
        return;
      }

      setState(() {});
    });
  }

  void _addMessage(String text, bool isUser,
      {bool canListen = false, String? reading, String? translation}) {
    if (!mounted) return;
    if (!isUser) _lastReplyKey = GlobalKey();
    setState(() {
      _chatItems.add(ChatBubble(
        key: isUser ? null : _lastReplyKey,
        text: text,
        isUser: isUser,
        canListen: canListen,
        onReplay: canListen
            ? () {
                if (!_isLoading) unawaited(_playAiVoice(text));
              }
            : null,
        reading: reading,
        translation: translation,
        avatarAsset: widget.avatarAsset,
        timestamp: DateTime.now(),
      ));
    });
    _scrollToBottom();
  }

  void _addGrammarFeedback(Map<String, dynamic> feedback) {
    setState(() {
      _chatItems.add(GrammarFeedbackBox(
        error: feedback['error'],
        correction: feedback['correction'],
        explanation: feedback['explanation'],
      ));
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _handleSendText(String text) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty ||
        _sessionId == null ||
        _isLoading ||
        _aiSpeaking ||
        _isRateLimited) {
      return;
    }

    setState(() {
      _isLoading = true;
      _requestError = null;
      _playbackError = null;
    });

    try {
      if (_isRecording) {
        await _stopListening();
      }
      if (!mounted) return;
      _currentVoiceText = '';
      _textBeforeCurrentSegment = '';
      _textController.text = trimmedText;
      _scrollToBottom();
      final response = await _apiService.chatWithAI(
        _sessionId!,
        trimmedText,
        conversationStyle: widget.conversationStyle,
      );
      if (!mounted) return;
      _textController.clear();
      // Suggestions answer the previous line only, so they go once it is answered.
      _suggestions = const [];
      _suggestionsOpen = false;
      _addMessage(trimmedText, true);

      setState(() => _isLoading = false);
      FocusScope.of(context).unfocus();
      // Show the text at once; waiting for the voice made replies feel slow.
      _showReply(response);
      unawaited(_playAiVoice(response['ai_reply'] as String));
    } catch (e) {
      if (!mounted) return;
      final status = e is RoleplayRequestException ? e.statusCode : null;
      if (e is RoleplayRequestException && e.retryAfterSeconds != null) {
        _startCooldown(e.retryAfterSeconds!);
      }
      setState(() {
        _isLoading = false;
        _requestError = switch (status) {
          429 => (e as RoleplayRequestException).limitMessage,
          401 => 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
          503 => 'AI tạm thời không khả dụng. Câu trả lời vẫn ở ô nhập.',
          _ => 'Gửi thất bại. Câu trả lời vẫn ở ô nhập để bạn gửi lại.',
        };
      });
    }
  }

  void _toggleRecording() {
    if (_micStarting ||
        _stoppingMic ||
        _isLoading ||
        _aiSpeaking ||
        _sessionId == null) return;
    if (_isRateLimited) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'AI đang quá tải, thử lại sau $_remainingCooldownSeconds giây.'),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    if (_isRecording) {
      unawaited(_stopListening());
    } else {
      FocusScope.of(context).unfocus();
      unawaited(_startListening());
    }
  }

  Future<void> _startListening() async {
    if (_speech.isListening || _micStarting) return;
    _micStarting = true;
    final attempt = ++_micAttempt;
    try {
      _isSpeechInitialized = _isSpeechInitialized || await _initSpeech();
      if (!mounted || attempt != _micAttempt) return;
      if (!_isSpeechInitialized) {
        _showMicError(
            'Không mở được micro. Hãy kiểm tra quyền micro và dịch vụ nhận dạng giọng nói.');
        return;
      }

      final locales = await _speech.locales();
      if (!mounted || attempt != _micAttempt) return;
      final japanese = locales.where((locale) =>
          locale.localeId.toLowerCase().split(RegExp('[-_]')).first == 'ja');
      final localeId = japanese.isEmpty ? 'ja-JP' : japanese.first.localeId;
      // Reading a chosen suggestion aloud replaces it instead of repeating it.
      _textBeforeCurrentSegment =
          _chosenSuggestion == null ? _textController.text.trimRight() : '';
      if (_textBeforeCurrentSegment.isNotEmpty)
        _textBeforeCurrentSegment += ' ';
      _currentVoiceText = '';
      _finalRecognition = Completer<void>();
      _recordingClock
        ..reset()
        ..start();
      setState(() {
        _isRecording = true;
        _soundLevel = 0;
        _requestError = null;
      });
      _recordingTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && _isRecording) setState(() {});
      });
      _micStartTimeout = Timer(const Duration(seconds: 4), () {
        if (!mounted || attempt != _micAttempt || _speech.isListening) return;
        _finishMicState();
        _showMicError('Micro không bắt đầu lắng nghe. Hãy thử lại.');
        unawaited(_cancelSpeech());
      });
      await _speech.listen(
        onResult: (result) {
          if (!mounted || !_isRecording || attempt != _micAttempt) return;
          if (result.recognizedWords.isNotEmpty) {
            _currentVoiceText = result.recognizedWords;
            final text = _textBeforeCurrentSegment + _currentVoiceText;
            _textController.value = TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            );
          }
          final recognition = _finalRecognition;
          if (result.finalResult &&
              recognition != null &&
              !recognition.isCompleted) {
            recognition.complete();
          }
        },
        onSoundLevelChange: (level) {
          if (mounted &&
              _isRecording &&
              attempt == _micAttempt &&
              level.isFinite) {
            setState(() => _soundLevel = level.clamp(0, 15).toDouble());
          }
        },
        listenOptions: stt.SpeechListenOptions(
          localeId: localeId,
          listenMode: stt.ListenMode.dictation,
          listenFor: const Duration(seconds: 45),
          pauseFor: const Duration(seconds: 4),
          cancelOnError: true,
          partialResults: true,
        ),
      );
    } catch (_) {
      if (mounted && attempt == _micAttempt) {
        _finishMicState();
        _showMicError(
            'Không thể bắt đầu ghi âm. Hãy thử lại hoặc nhập bằng bàn phím.');
      }
    } finally {
      _micStarting = false;
    }
  }

  Future<void> _cancelSpeech() async {
    try {
      await _speech.cancel();
    } catch (error) {
      debugPrint('Could not cancel speech recognition: $error');
    }
  }

  Future<void> _cancelVoiceRecording() async {
    if (_stoppingMic) return;
    _finishMicState();
    setState(() {
      _textController.text = _textBeforeCurrentSegment.trimRight();
      _currentVoiceText = '';
    });
    await _cancelSpeech();
  }

  Future<void> _stopListening() async {
    if (_stoppingMic) return;
    _stoppingMic = true;
    try {
      if (_speech.isListening) await _speech.stop();
      await _finalRecognition?.future.timeout(
        const Duration(milliseconds: 750),
        onTimeout: () {},
      );
    } catch (_) {
      _showMicError('Không thể dừng micro. Hãy thử lại.');
    } finally {
      _finishMicState();
      if (_currentVoiceText.isEmpty && _requestError == null) {
        _showMicError(_noSpeechMessage);
      }
      await _cancelSpeech();
      _stoppingMic = false;
    }
  }

  Future<void> _endConversation() async {
    final shouldEnd = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kết thúc cuộc trò chuyện?'),
        content: const Text(
          'Sau khi kết thúc, bạn có thể xem lại nội dung cuộc hội thoại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.errorRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Kết thúc'),
          ),
        ],
      ),
    );

    if (shouldEnd != true || !mounted) return;
    await _skipAiVoice();
    if (!mounted) return;

    if (_isRecording || _micStarting) {
      _finishMicState();
      if (_isSpeechInitialized) await _cancelSpeech();
    }

    _cooldownTimer?.cancel();
    _sessionClock.stop();
    if (mounted && _sessionId != null) {
      final action = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => RoleplayHistoryDetailScreen(
            sessionId: _sessionId!,
            fallbackTitle: widget.scenarioTitle ?? widget.title,
            showSummary: widget.scenarioTitle != null,
            duration: _sessionClock.elapsed,
            reviewWords: widget.reviewWords,
            roleplayService: _apiService,
          ),
        ),
      );
      if (mounted) Navigator.of(context).pop(action);
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    final playback = _aiPlayback;
    _aiPlayback = null;
    if (playback != null && !playback.isCompleted) playback.complete();
    _aiPlayer?.dispose();
    _cooldownTimer?.cancel();
    _recordingTicker?.cancel();
    _micStartTimeout?.cancel();
    if (_speech.isListening) unawaited(_cancelSpeech());
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RoleplayTheme.canvas(context),
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.primaryText(context),
        centerTitle: false,
        title: Row(
          children: [
            CircleAvatar(
              backgroundColor: RoleplayTheme.inset(context),
              backgroundImage: widget.avatarAsset == null
                  ? null
                  : AssetImage('assets/images/${widget.avatarAsset}'),
              child: widget.avatarAsset == null
                  ? Icon(Icons.person, color: RoleplayTheme.accentInk(context))
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.successGreen,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                          child: Text(
                        widget.scenarioTitle ?? 'AI Sensei',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.secondaryText(context),
                          fontWeight: FontWeight.normal,
                        ),
                      )),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Kết thúc cuộc trò chuyện',
            icon: const Icon(Icons.call_end_rounded),
            color: AppColors.errorRed,
            onPressed: _isLoading ? null : _endConversation,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isLoading)
            const LinearProgressIndicator(
                minHeight: 2,
                color: RoleplayTheme.accent,
                backgroundColor: Colors.transparent),
          if (_requestError case final message?)
            ListTile(
              dense: true,
              title: Text(message),
              trailing: _sessionId == null
                  ? TextButton(
                      onPressed: _initializeChat,
                      child: const Text('Thử lại'),
                    )
                  : null,
            ),
          if (_isRateLimited)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
              color: AppColors.goldLight,
              child: Row(
                children: [
                  const Icon(Icons.hourglass_top_rounded,
                      size: 16, color: AppColors.warningYellow),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bạn có thể gửi lại sau $_remainingCooldownSeconds giây.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.primaryText(context),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(color: RoleplayTheme.canvas(context)),
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
                itemCount: _chatItems.length + 1 + (_isLoading ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(children: [
                      if (widget.coverAsset case final cover?)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 900),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Image.asset('assets/images/$cover',
                                  width: double.infinity,
                                  height: 110,
                                  fit: BoxFit.cover),
                            ),
                          ),
                        ),
                      _buildScenarioCard(context),
                    ]);
                  }
                  if (_isLoading && index == _chatItems.length + 1) {
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 900),
                        child: _buildTypingIndicator(context),
                      ),
                    );
                  }
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: _chatItems[index - 1],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          if (_aiSpeaking)
            _buildAiPlaybackStatus(context)
          else if (_playbackError case final error?)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(error, textAlign: TextAlign.center),
            ),
          if (_isRecording)
            _buildRecordingPanel(context)
          else ...[
            if (_suggestions.isNotEmpty && !_isLoading && !_aiSpeaking)
              ListenableBuilder(
                listenable: _textController,
                builder: (context, _) => SuggestionTray(
                  suggestions: _suggestions,
                  open: _suggestionsOpen,
                  chosen: _chosenSuggestion,
                  onOpenChanged: _setSuggestionsOpen,
                  onSelect: _chooseSuggestion,
                ),
              ),
            _buildComposer(context),
          ],
        ],
      ),
    );
  }

  Widget _buildScenarioCard(BuildContext context) {
    final titleColor = AppColors.primaryText(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 20),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.surface(context),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.border(context)),
            boxShadow: [
              BoxShadow(
                color: AppColors.shadow(context),
                blurRadius: 18,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.softAccentSurface(
                      context, RoleplayTheme.accent),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.theater_comedy_rounded,
                    color: RoleplayTheme.accentInk(context)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TÌNH HUỐNG LUYỆN TẬP',
                      style: TextStyle(
                        color: AppColors.secondaryText(context),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.description,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _SessionTag(
                          icon: Icons.person_outline,
                          label: widget.learnerRole == null
                              ? widget.title
                              : "Bạn: ${widget.learnerRole} · AI: ${widget.partnerRole}",
                        ),
                        _SessionTag(
                          icon: Icons.psychology_alt_outlined,
                          label: widget.conversationStyle == 'natural'
                              ? 'Trò chuyện tự nhiên'
                              : 'Vừa trò chuyện vừa học',
                        ),
                        _SessionTag(
                          icon: Icons.translate_rounded,
                          label: widget.mode == 'keigo'
                              ? 'Lịch sự (Keigo)'
                              : 'Thân mật (thể thường)',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypingIndicator(BuildContext context) {
    return Card(
      color: RoleplayTheme.inset(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Column(
          children: [
            if (_sessionId != null && _textController.text.isNotEmpty) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Bạn vừa nói: ${_textController.text}'),
              ),
              const SizedBox(height: 14),
            ],
            const CircularProgressIndicator(
                color: RoleplayTheme.accent, strokeWidth: 3),
            const SizedBox(height: 12),
            Text(_sessionId == null
                ? 'Đang chuẩn bị tình huống…'
                : 'AI đang chuẩn bị câu trả lời…'),
          ],
        ),
      ),
    );
  }

  Widget _buildAiPlaybackStatus(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Icon(Icons.graphic_eq_rounded,
              color: RoleplayTheme.accentInk(context)),
          Text('${widget.title} đang nói…'),
          TextButton(onPressed: _skipAiVoice, child: const Text('Bỏ qua')),
        ],
      ),
    );
  }

  Widget _buildRecordingPanel(BuildContext context) {
    final seconds = _recordingClock.elapsed.inSeconds;
    final elapsed =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    final muted = AppColors.secondaryText(context);
    final status = Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.softAccentSurface(context, RoleplayTheme.accent),
            shape: BoxShape.circle,
          ),
          child: const Padding(
            padding: EdgeInsets.all(10),
            child:
                Icon(Icons.mic_rounded, color: RoleplayTheme.accent, size: 20),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Đang ghi âm',
                  style: Theme.of(context).textTheme.titleSmall),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _textController,
                builder: (context, value, _) {
                  final transcript = _currentVoiceText.trim();
                  return Text(
                    transcript.isEmpty ? 'Hãy nói bằng tiếng Nhật' : transcript,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted, fontSize: 12),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(elapsed,
            style: TextStyle(color: muted, fontFeatures: const [
              FontFeature.tabularFigures(),
            ])),
      ],
    );
    final controls = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        TextButton(
          onPressed: _cancelVoiceRecording,
          style: TextButton.styleFrom(foregroundColor: muted),
          child: const Text('Hủy'),
        ),
        FilledButton.icon(
          onPressed: _toggleRecording,
          style: RoleplayTheme.primaryButton,
          icon: const Icon(Icons.stop_rounded, size: 20),
          label: const Text('Dừng ghi'),
        ),
      ],
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surface(context),
              border: Border.all(color: AppColors.border(context)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: LayoutBuilder(builder: (context, constraints) {
                if (constraints.maxWidth < 580) {
                  return Column(children: [
                    status,
                    const SizedBox(height: 6),
                    Align(alignment: Alignment.centerRight, child: controls),
                  ]);
                }
                return Row(children: [
                  Expanded(child: status),
                  const SizedBox(width: 20),
                  ExcludeSemantics(
                    child: SizedBox(
                      height: 34,
                      child: Row(children: [
                        for (final factor in const [
                          .3,
                          .65,
                          .45,
                          1.0,
                          .55,
                          .8,
                          .35
                        ])
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 90),
                            width: 3,
                            height: 5 + _soundLevel * factor * 1.7,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: RoleplayTheme.accent,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ]),
                    ),
                  ),
                  const SizedBox(width: 20),
                  controls,
                ]);
              }),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildComposer(BuildContext context) {
    final disabled =
        _isLoading || _aiSpeaking || _isRateLimited || _sessionId == null;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        border: Border(top: BorderSide(color: AppColors.border(context))),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow(context, opacity: .07),
            blurRadius: 18,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 940),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Tooltip(
                    message:
                        _isRecording ? 'Dừng ghi âm' : 'Nói bằng tiếng Nhật',
                    child: IgnorePointer(
                      ignoring: disabled,
                      child: Opacity(
                        opacity: disabled ? .5 : 1,
                        child: RoleplayMicButton(
                          isRecording: _isRecording,
                          onTap: _toggleRecording,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 54),
                      decoration: BoxDecoration(
                        color: AppColors.inputFill(context),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.border(context)),
                      ),
                      child: TextField(
                        controller: _textController,
                        readOnly: disabled,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        style: TextStyle(
                          fontSize: 15,
                          color: AppColors.primaryText(context),
                        ),
                        decoration: InputDecoration(
                          hintText: 'Nhập câu trả lời bằng tiếng Nhật…',
                          hintStyle: TextStyle(
                            color: AppColors.tertiaryText(context),
                            fontSize: 14,
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 15,
                          ),
                        ),
                        onTap: () {
                          if (_suggestionsOpen) _setSuggestionsOpen(false);
                        },
                        onSubmitted: (value) {
                          if (!disabled) _handleSendText(value);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 52,
                    height: 52,
                    child: IconButton.filled(
                      tooltip: 'Gửi câu trả lời',
                      onPressed: disabled
                          ? null
                          : () => _handleSendText(_textController.text),
                      style: IconButton.styleFrom(
                        backgroundColor: RoleplayTheme.actionBackground,
                        foregroundColor: RoleplayTheme.onAction,
                        disabledBackgroundColor: AppColors.tertiaryText(context)
                            .withValues(alpha: .3),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(17),
                        ),
                      ),
                      icon: const Icon(Icons.arrow_upward_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SessionTag extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SessionTag({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.inputFill(context),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: RoleplayTheme.accent),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: AppColors.secondaryText(context),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
