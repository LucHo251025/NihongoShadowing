import 'package:flutter/material.dart';

class RoadmapHeader extends StatelessWidget {
  final String title;
  final double progress;
  final int completed;
  final int total;
  final String? levelBadge;

  const RoadmapHeader({
    super.key,
    required this.title,
    required this.progress,
    required this.completed,
    required this.total,
    this.levelBadge,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient:
              LinearGradient(colors: [Color(0xFF103C36), Color(0xFF1A6C60)]),
        ),
        child: Stack(
          children: [
            const Positioned(
              right: 6,
              top: -36,
              child: ExcludeSemantics(
                child: Text('道',
                    style: TextStyle(
                        fontSize: 184,
                        color: Color(0x1FFFFFFF),
                        fontWeight: FontWeight.w800)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: LayoutBuilder(builder: (context, constraints) {
                final heading = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      levelBadge == null
                          ? '日本語  /  TIẾNG NHẬT'
                          : '日本語  /  CẤP ĐỘ $levelBadge',
                      style: const TextStyle(
                          color: Color(0xFFBCE8DB),
                          fontSize: 12,
                          letterSpacing: 1.5,
                          fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(title,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            height: 1.12,
                            fontWeight: FontWeight.w800)),
                  ],
                );
                final meter = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$completed / $total bài hoàn thành',
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: progress,
                      color: const Color(0xFFAEEAD6),
                      backgroundColor: const Color(0xFF517F75),
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ],
                );
                if (constraints.maxWidth >= 600) {
                  return Row(
                    children: [
                      Expanded(child: heading),
                      const SizedBox(width: 24),
                      SizedBox(width: 235, child: meter),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [heading, const SizedBox(height: 16), meter],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}
