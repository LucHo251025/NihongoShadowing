import 'package:flutter/material.dart';

import 'roadmap_model.dart';

const _stamps = [
  ('Khởi hành', Icons.train_rounded),
  ('Qua phố nhỏ', Icons.storefront_rounded),
  ('Ghé vườn hoa', Icons.local_florist_rounded),
  ('Qua cầu', Icons.water_rounded),
  ('Lên đồi', Icons.terrain_rounded),
  ('Chạm đỉnh', Icons.flag_rounded),
];

List<ChapterModel> buildRoadmapChapters(
  String level,
  List<LessonModel> catalog,
) {
  final lessons = catalog.where((lesson) => !lesson.isDraft).toList();
  final drafts = catalog.where((lesson) => lesson.isDraft).toList();
  final chapters = <ChapterModel>[];
  var start = 0;
  while (start < lessons.length) {
    final length = start == 0 ? 3 : 5;
    final end = (start + length).clamp(0, lessons.length);
    final units = lessons.sublist(start, end);
    final index = chapters.length;
    final (title, icon) = index < _stamps.length
        ? _stamps[index]
        : ('Trạm ${index + 1}', Icons.flag_rounded);
    chapters.add(ChapterModel(
      id: '$level:${units.first.id}:${units.last.id}',
      title: title,
      isLocked: units.every((lesson) => lesson.status == LessonStatus.locked),
      lessons: units,
      stampIcon: icon,
    ));
    start = end;
  }
  if (drafts.isNotEmpty) {
    chapters.add(ChapterModel(
      id: '$level:drafts',
      title: 'Đang biên soạn',
      isLocked: true,
      lessons: drafts,
    ));
  }
  return chapters;
}
