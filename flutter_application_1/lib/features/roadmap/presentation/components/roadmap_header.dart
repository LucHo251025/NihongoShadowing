import 'package:flutter/material.dart';

class RoadmapHeader extends StatelessWidget {
  const RoadmapHeader({
    super.key,
    required this.title,
    required this.progress,
    required this.completed,
    required this.total,
    this.levelBadge,
    this.nextLesson,
    this.onContinue,
  });

  final String title;
  final double progress;
  final int completed;
  final int total;
  final String? levelBadge;
  final String? nextLesson;
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const blush = Color(0xFFFFE6EE);
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient:
              LinearGradient(colors: [Color(0xFF542438), Color(0xFF80374F)]),
        ),
        child: CustomPaint(
          painter: const _ContourPainter(),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: LayoutBuilder(builder: (context, constraints) {
              final overview = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (levelBadge != null)
                    Text('Hành trình JLPT $levelBadge',
                        style: text.labelLarge?.copyWith(
                          color: blush,
                          fontWeight: FontWeight.w700,
                        )),
                  const SizedBox(height: 8),
                  Text(title,
                      style: text.headlineMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      )),
                  const SizedBox(height: 18),
                  Text('$completed/$total bài hoàn thành',
                      style: text.labelLarge?.copyWith(
                        color: const Color(0xFFFBE0E9),
                      )),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: LinearProgressIndicator(
                      value: progress,
                      color: blush,
                      backgroundColor: const Color(0xFFA8647D),
                      borderRadius: BorderRadius.circular(8),
                      minHeight: 7,
                    ),
                  ),
                ],
              );
              final next = nextLesson;
              if (next == null || onContinue == null) return overview;
              final nextCard = Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF703247),
                  border: Border.all(color: const Color(0xFFA85C76)),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Bài tiếp theo',
                        style: text.labelLarge?.copyWith(color: blush)),
                    const SizedBox(height: 4),
                    Text(next,
                        style: text.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        )),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: onContinue,
                      style: FilledButton.styleFrom(
                        backgroundColor: blush,
                        foregroundColor: const Color(0xFF542438),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Học tiếp'),
                    ),
                  ],
                ),
              );
              if (constraints.maxWidth >= 650) {
                return Row(children: [
                  Expanded(child: overview),
                  const SizedBox(width: 24),
                  Expanded(child: nextCard),
                ]);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [overview, const SizedBox(height: 20), nextCard],
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _ContourPainter extends CustomPainter {
  const _ContourPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = const Color(0x46E9AABF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var index = 0; index < 9; index++) {
      final offset = index * 12.0;
      canvas.drawPath(
        Path()
          ..moveTo(size.width * .30 + offset, size.height + 5)
          ..cubicTo(
              size.width * .39 + offset,
              size.height * .19,
              size.width * .58 + offset,
              size.height * 1.10,
              size.width * .67 + offset,
              size.height * .46)
          ..quadraticBezierTo(
              size.width * .74 + offset, -offset, size.width, -offset),
        ink,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ContourPainter oldDelegate) => false;
}
