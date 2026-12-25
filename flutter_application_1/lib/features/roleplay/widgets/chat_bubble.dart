import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../roleplay_theme.dart';
import 'roleplay_listen_button.dart';

class ChatBubble extends StatefulWidget {
  final String text;
  final bool isUser;

  final bool canListen;
  final VoidCallback? onReplay;
  final String? reading;
  final String? translation;
  final String? avatarAsset;
  final DateTime? timestamp;

  const ChatBubble(
      {super.key,
      required this.text,
      required this.isUser,
      this.canListen = false,
      this.onReplay,
      this.reading,
      this.translation,
      this.avatarAsset,
      this.timestamp});

  @override
  State<ChatBubble> createState() => _ChatBubbleState();
}

class _ChatBubbleState extends State<ChatBubble> {
  bool _showReading = false;
  bool _showTranslation = false;

  bool get isUser => widget.isUser;

  @override
  Widget build(BuildContext context) {
    final foreground =
        isUser ? RoleplayTheme.onAction : AppColors.primaryText(context);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width < 600
              ? MediaQuery.sizeOf(context).width * .82
              : 620,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!isUser) ...[
                Container(
                  width: 34,
                  height: 34,
                  margin: const EdgeInsets.only(right: 9, bottom: 3),
                  decoration: BoxDecoration(
                    color: AppColors.softAccentSurface(
                      context,
                      RoleplayTheme.accent,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: widget.avatarAsset == null
                      ? const Icon(
                          Icons.auto_awesome_rounded,
                          color: RoleplayTheme.accent,
                          size: 18,
                        )
                      : CircleAvatar(
                          backgroundImage: AssetImage(
                              'assets/images/${widget.avatarAsset}')),
                ),
              ],
              Flexible(
                child: Column(
                  crossAxisAlignment: isUser
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding:
                          const EdgeInsets.only(left: 4, right: 4, bottom: 5),
                      child: Text(
                        isUser ? 'BẠN' : 'AI SENSEI',
                        style: TextStyle(
                          color: AppColors.secondaryText(context),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: isUser
                            ? RoleplayTheme.actionBackground
                            : AppColors.surface(context),
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(20),
                          topRight: const Radius.circular(20),
                          bottomLeft: Radius.circular(isUser ? 20 : 6),
                          bottomRight: Radius.circular(isUser ? 6 : 20),
                        ),
                        border: isUser
                            ? null
                            : Border.all(
                                color: AppColors.border(context),
                              ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.shadow(context, opacity: .045),
                            blurRadius: 14,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 17,
                          vertical: 13,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_showReading && widget.reading != null)
                              Text(widget.reading!,
                                  style: TextStyle(
                                      color: AppColors.secondaryText(context))),
                            SelectableText(
                              widget.text,
                              style: TextStyle(
                                color: foreground,
                                fontSize: 17,
                                fontWeight:
                                    isUser ? FontWeight.w600 : FontWeight.w500,
                                height: 1.55,
                              ),
                            ),
                            if (widget.canListen ||
                                widget.reading != null ||
                                widget.translation != null) ...[
                              const Divider(),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (widget.onReplay case final replay?)
                                    TextButton.icon(
                                      onPressed: replay,
                                      style: TextButton.styleFrom(
                                          foregroundColor:
                                              RoleplayTheme.accentInk(context)),
                                      icon:
                                          const Icon(Icons.volume_up_outlined),
                                      label: const Text('Nghe lại'),
                                    )
                                  else if (widget.canListen)
                                    RoleplayListenButton(text: widget.text),
                                  if (widget.reading != null)
                                    TextButton(
                                      onPressed: () => setState(
                                          () => _showReading = !_showReading),
                                      child: Text(
                                          _showReading ? 'Ẩn cách đọc' : 'あ/A'),
                                    ),
                                  if (widget.translation case final translation?
                                      when translation.isNotEmpty)
                                    TextButton(
                                      onPressed: () => setState(() =>
                                          _showTranslation = !_showTranslation),
                                      child: Text(_showTranslation
                                          ? 'Ẩn bản dịch'
                                          : 'Bản dịch'),
                                    ),
                                ],
                              ),
                              if (_showTranslation &&
                                  widget.translation != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(widget.translation!,
                                      style: TextStyle(
                                          color: AppColors.secondaryText(
                                              context))),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (widget.timestamp case final time?)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                            TimeOfDay.fromDateTime(time).format(context),
                            style: TextStyle(
                                fontSize: 11,
                                color: AppColors.secondaryText(context))),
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
}
