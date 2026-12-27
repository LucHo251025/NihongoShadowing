import 'package:flutter/material.dart';

typedef _Cover = ({IconData icon, Color background, Color color});

const _pink = (background: Color(0xFFFFE4EA), color: Color(0xFFB81F43));
const _teal = (background: Color(0xFFD8F3EE), color: Color(0xFF1F7A7C));
const _amber = (background: Color(0xFFFFF0CC), color: Color(0xFF9A5B00));
const _purple = (background: Color(0xFFEDE4FB), color: Color(0xFF6B3FA0));
const _blue = (background: Color(0xFFDFEBFF), color: Color(0xFF2459A8));

/// Words of a title and the picture they stand for; the first match wins.
const _subjects = [
  (['ôn tập'], Icons.forum_rounded, _purple),
  (['ramen'], Icons.ramen_dining_rounded, _amber),
  (['gọi món', 'nhà hàng', 'quán'], Icons.restaurant_rounded, _amber),
  (['mua sắm', 'cửa hàng'], Icons.shopping_bag_rounded, _teal),
  (['hỏi đường', 'nhà ga'], Icons.signpost_rounded, _blue),
  (['làm quen', 'bạn bè'], Icons.groups_rounded, _teal),
  (['giới thiệu'], Icons.badge_rounded, _purple),
  (['chào'], Icons.waving_hand_rounded, _pink),
  (['hỏi giờ', 'lịch', 'thời gian'], Icons.schedule_rounded, _blue),
  (['đi học', 'lớp', 'trường'], Icons.school_rounded, _purple),
  (['sinh hoạt', 'hằng ngày'], Icons.home_rounded, _teal),
  (['gia đình'], Icons.family_restroom_rounded, _pink),
  (['thời tiết'], Icons.wb_sunny_rounded, _amber),
  (['sở thích'], Icons.music_note_rounded, _pink),
];

_Cover _coverFor(String title) {
  final text = title.toLowerCase();
  for (final (words, icon, tone) in _subjects) {
    if (words.any(text.contains)) {
      return (icon: icon, background: tone.background, color: tone.color);
    }
  }
  return (
    icon: Icons.record_voice_over_rounded,
    background: _pink.background,
    color: _pink.color,
  );
}

/// Stands in for a topic's picture, and needs no network.
class TopicCover extends StatelessWidget {
  const TopicCover({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final cover = _coverFor(title);
    Widget circle(double size) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.45),
          ),
        );
    return ExcludeSemantics(
      child: ColoredBox(
        color: cover.background,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          alignment: Alignment.center,
          children: [
            Positioned(left: -30, bottom: -50, child: circle(120)),
            Positioned(right: 50, top: -60, child: circle(110)),
            Icon(cover.icon, size: 52, color: cover.color),
          ],
        ),
      ),
    );
  }
}
