import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../../core/theme/app_colors.dart';
import 'youtube_demo_lesson.dart';
import 'youtube_practice_range.dart';
import 'youtube_practice_session.dart';

class YoutubePracticeScreen extends StatefulWidget {
  const YoutubePracticeScreen({
    super.key,
    required this.videoId,
    required this.demoLesson,
    required this.onBack,
    required this.onRangeConfirmed,
    this.initialHistory,
    this.historyUser,
  });

  final String videoId;
  final Future<YoutubeDemoLesson> demoLesson;
  final YoutubePracticeHistoryEntry? initialHistory;
  final User? historyUser;
  final VoidCallback onBack;
  final void Function(String videoId, String title, PracticeRange range)
      onRangeConfirmed;

  @override
  State<YoutubePracticeScreen> createState() => _YoutubePracticeScreenState();
}

class _YoutubePracticeScreenState extends State<YoutubePracticeScreen> {
  Key _playerKey = UniqueKey();
  // Keeps the typed link when a new video replaces the session.
  final _formKey = GlobalKey();
  late String _videoId = widget.videoId;
  late YoutubePracticeHistoryEntry? _initialHistory = widget.initialHistory;

  bool _changingVideo = false;
  late final _video = ValueNotifier<({String title, String author})>(
      (title: widget.initialHistory?.title ?? '', author: ''));

  @override
  void dispose() {
    _video.dispose();
    super.dispose();
  }

  void _openVideo(String videoId) => setState(() {
        _changingVideo = false;
        _video.value = (title: '', author: '');
        _videoId = videoId;
        _initialHistory = null;
        _playerKey = UniqueKey();
      });

  @override
  Widget build(BuildContext context) {
    // The video and its buttons need nearly all the height of a sideways phone.
    final Size(:width, :height) = MediaQuery.sizeOf(context);
    final short = height < 420;
    // The smallest phones also lose height to the status and gesture bars.
    final tiny = height < 370;
    return PopupMenuTheme(
      data: PopupMenuThemeData(
        color: AppColors.surface(context),
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: tiny ? 44 : (short ? 48 : null),
          leading: BackButton(onPressed: widget.onBack),
          title: _buildTitle(showAuthor: !short),
          actions: [
            if (width >= 600)
              OutlinedButton(
                onPressed: _toggleVideoForm,
                child: Text(_changingVideo ? 'Đóng' : 'Đổi video'),
              )
            else
              IconButton(
                tooltip: _changingVideo ? 'Đóng' : 'Đổi video',
                onPressed: _toggleVideoForm,
                icon: Icon(_changingVideo ? Icons.close : Icons.link),
              ),
            const SizedBox(width: 12),
          ],
        ),
        body: FutureBuilder<YoutubeDemoLesson>(
          future: widget.demoLesson,
          builder: (context, snapshot) {
            final demo = snapshot.data;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1320),
                child: Padding(
                  padding: short
                      ? EdgeInsets.fromLTRB(20, tiny ? 0 : 8, 20, 0)
                      : EdgeInsets.all(width < 600 ? 14 : 20),
                  child: YoutubePracticeSession(
                    key: _playerKey,
                    videoId: _videoId,
                    demo: demo?.videoId == _videoId ? demo : null,
                    initialRange: _initialHistory?.range,
                    initialHistory: _initialHistory,
                    historyUser: widget.historyUser,
                    onRangeConfirmed: widget.onRangeConfirmed,
                    onBack: widget.onBack,
                    onVideoInfo: (title, author) =>
                        _video.value = (title: title, author: author),
                    header: Visibility(
                      key: _formKey,
                      visible: _changingVideo,
                      maintainState: true,
                      child: Padding(
                        // The field's label sits on its top edge.
                        padding: const EdgeInsets.only(top: 8, bottom: 16),
                        child: YoutubeVideoForm(
                          initialVideoId: widget.videoId,
                          demoVideoId: demo?.videoId,
                          onOpen: _openVideo,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _toggleVideoForm() => setState(() => _changingVideo = !_changingVideo);

  Widget _buildTitle({required bool showAuthor}) => ValueListenableBuilder(
        valueListenable: _video,
        builder: (context, video, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              video.title.isEmpty ? 'Shadowing YouTube' : video.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            if (showAuthor && video.author.isNotEmpty)
              Text(
                video.author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13, color: AppColors.secondaryText(context)),
              ),
          ],
        ),
      );
}

class YoutubeVideoForm extends StatefulWidget {
  const YoutubeVideoForm({
    super.key,
    this.initialVideoId,
    this.demoVideoId,
    required this.onOpen,
  });

  final String? initialVideoId;
  final String? demoVideoId;
  final ValueChanged<String> onOpen;

  @override
  State<YoutubeVideoForm> createState() => _YoutubeVideoFormState();
}

class _YoutubeVideoFormState extends State<YoutubeVideoForm> {
  static const _youtubeHosts = {
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'youtu.be',
  };
  static const _inlineMinWidth = 520.0;

  late final _link = TextEditingController(
    text:
        widget.initialVideoId == null ? '' : _videoLink(widget.initialVideoId!),
  );
  String? _error;

  String _videoLink(String videoId) =>
      Uri.https('www.youtube.com', '/watch', {'v': videoId}).toString();

  void _openLink() {
    final link = _link.text.trim();
    final uri = Uri.tryParse(link);
    final isYoutubeLink = uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        _youtubeHosts.contains(uri.host);
    final id =
        isYoutubeLink ? YoutubePlayerController.convertUrlToId(link) : null;
    if (id == null) {
      setState(() => _error = 'Hãy nhập một link video YouTube.');
      return;
    }
    _open(id);
  }

  void _open(String id) {
    if (_error != null) setState(() => _error = null);
    FocusScope.of(context).unfocus();
    widget.onOpen(id);
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final demo = widget.demoVideoId;
    final input = TextField(
      controller: _link,
      decoration: InputDecoration(
        labelText: 'Link video YouTube',
        border: const OutlineInputBorder(),
        errorText: _error,
      ),
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.go,
      onSubmitted: (_) => _openLink(),
    );
    final actions = Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        FilledButton(onPressed: _openLink, child: const Text('Mở video')),
        OutlinedButton(
          onPressed: demo == null
              ? null
              : () {
                  _link.text = _videoLink(demo);
                  _open(demo);
                },
          child: const Text('Demo'),
        ),
      ],
    );
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth >= _inlineMinWidth) {
        return Row(children: [
          Expanded(child: input),
          const SizedBox(width: 16),
          actions
        ]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [input, const SizedBox(height: 12), actions],
      );
    });
  }
}
