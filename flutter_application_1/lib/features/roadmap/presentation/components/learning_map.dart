import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/roadmap_model.dart';

class MapStop {
  const MapStop({
    required this.title,
    required this.icon,
    required this.status,
    this.onTap,
    this.subtitle,
    this.milestoneLabel,
  });

  final String title;
  final String? subtitle;
  final String? milestoneLabel;
  final IconData icon;
  final LessonStatus status;
  final VoidCallback? onTap;
}

class LearningMap extends StatelessWidget {
  const LearningMap({super.key, required this.stops});

  final List<MapStop> stops;

  @override
  Widget build(BuildContext context) {
    if (stops.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final wide = width >= 590;
      final extraHeight =
          math.max(0.0, MediaQuery.textScalerOf(context).scale(32) - 32);
      final rowHeight = (wide ? 196.0 : 170.0) + extraHeight;
      final rows = wide ? (stops.length / 3).ceil() : stops.length;
      final height = rows * rowHeight + (wide ? 38.0 : 16.0);
      final labelWidth = wide ? math.min(196.0, width * .27) : width * .61;
      final points = <Offset>[];
      for (var i = 0; i < stops.length; i++) {
        if (wide) {
          final row = i ~/ 3;
          final column = row.isEven ? i % 3 : 2 - i % 3;
          final fraction = stops.length == 1 ? .5 : .17 + column * .33;
          points.add(Offset(
              width * fraction, 63 + row * rowHeight + (column == 1 ? 16 : 0)));
        } else {
          final fraction = stops.length == 1
              ? .5
              : i.isEven
                  ? .34
                  : .66;
          points.add(Offset(width * fraction, 58 + i * rowHeight));
        }
      }
      return ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: height,
          child: Stack(children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _TerrainPainter(
                  points: points,
                  completed: stops
                      .map((s) => s.status == LessonStatus.completed)
                      .toList(),
                  wide: wide,
                  dark: theme.brightness == Brightness.dark,
                  accent: theme.colorScheme.primary,
                ),
              ),
            ),
            for (final (index, stop) in stops.indexed)
              Positioned(
                left: points[index].dx - labelWidth / 2,
                top: points[index].dy - 30,
                width: labelWidth,
                child: _Waypoint(stop: stop, number: index + 1),
              ),
          ]),
        ),
      );
    });
  }
}

class _Waypoint extends StatelessWidget {
  const _Waypoint({required this.stop, required this.number});

  final MapStop stop;
  final int number;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = stop.status == LessonStatus.inProgress;
    final done = stop.status == LessonStatus.completed;
    final accent = active || done;
    final state = active
        ? 'Đang học'
        : done
            ? 'Đã qua'
            : 'Chưa mở';
    final foreground = active ? colors.onPrimary : colors.onSurfaceVariant;
    return Semantics(
      label: 'Điểm $number, ${stop.title}, $state',
      button: stop.onTap != null,
      onTap: stop.onTap,
      child: ExcludeSemantics(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: stop.onTap,
            borderRadius: BorderRadius.circular(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active ? colors.primary : colors.surfaceContainerLow,
                    border: Border.all(
                      color: accent ? colors.primary : colors.outlineVariant,
                      width: active ? 3 : 2,
                    ),
                    boxShadow: [
                      if (active)
                        BoxShadow(
                            color: colors.primary.withValues(alpha: .22),
                            spreadRadius: 7),
                      const BoxShadow(
                          color: Color(0x2400120D),
                          offset: Offset(0, 3),
                          blurRadius: 7),
                    ],
                  ),
                  child: Icon(
                    done
                        ? Icons.check_rounded
                        : active
                            ? stop.icon
                            : Icons.lock_outline_rounded,
                    color: done ? colors.primary : foreground,
                    size: active ? 29 : 23,
                  ),
                ),
                const SizedBox(height: 7),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: active
                        ? colors.primaryContainer
                        : colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: active ? colors.primary : colors.outlineVariant),
                  ),
                  child: Text(
                    '${stop.milestoneLabel ?? 'UNIT ${number.toString().padLeft(2, '0')}'} · ${stop.title}${stop.subtitle == null ? '' : '\n${stop.subtitle}'}',
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color:
                          active ? colors.onPrimaryContainer : colors.onSurface,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TerrainPainter extends CustomPainter {
  const _TerrainPainter({
    required this.points,
    required this.completed,
    required this.wide,
    required this.dark,
    required this.accent,
  });

  final List<Offset> points;
  final List<bool> completed;
  final bool wide;
  final bool dark;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final ground = dark ? const Color(0xFF203B32) : const Color(0xFFFFF0F5);
    final land = dark ? const Color(0xFF2A4839) : const Color(0xFFFFE1EB);
    final contours = dark ? const Color(0xFF3A5746) : const Color(0xFFF1BDCE);
    final water = dark ? const Color(0xFF264B50) : const Color(0xFFE7DFFA);
    final paint = Paint()..color = ground;
    canvas.drawRect(Offset.zero & size, paint);

    Offset position(double x, double y) =>
        Offset(x * size.width, y * size.height);
    for (final (x, y) in [(.07, .18), (.94, .46), (.09, .78), (.78, 1.02)]) {
      final center = position(x, y);
      final rx = size.width * .21;
      final ry = math.min(116.0, size.height * .24);
      final hill =
          Rect.fromCenter(center: center, width: rx * 2, height: ry * 2);
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(-.32);
      canvas.translate(-center.dx, -center.dy);
      canvas.drawOval(hill, paint..color = land);
      for (final inset in [10.0, 21.0, 33.0]) {
        if (rx > inset && ry > inset) {
          canvas.drawOval(
              hill.deflate(inset),
              paint
                ..color = contours
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1);
        }
      }
      canvas.restore();
      paint.style = PaintingStyle.fill;
    }

    final river = Path()
      ..moveTo(-24, size.height * .69)
      ..cubicTo(size.width * .25, size.height * .39, size.width * .32,
          size.height * .88, size.width * .61, size.height * .57)
      ..cubicTo(size.width * .81, size.height * .36, size.width * .93,
          size.height * .56, size.width + 26, size.height * .33);
    canvas.drawPath(
        river,
        paint
          ..color = water
          ..style = PaintingStyle.stroke
          ..strokeWidth = wide ? 30 : 19);
    canvas.drawPath(
        river.shift(const Offset(0, 4)),
        paint
          ..color = ground.withValues(alpha: .6)
          ..strokeWidth = 1.5);

    paint.style = PaintingStyle.fill;
    for (final (x, y) in [
      (.08, .37),
      (.85, .12),
      (.08, .87),
      (.92, .83),
      (.52, .64)
    ]) {
      final center = position(x, y);
      _tree(canvas, center, contours, 12);
      _tree(canvas, center.translate(15, 10), contours, 9);
      _tree(canvas, center.translate(-13, 13), contours, 8);
    }

    final roadEdge = dark ? const Color(0xFF436052) : const Color(0xFFE3AFBF);
    final road = dark ? const Color(0xFF5B6C54) : const Color(0xFFFFFFFF);
    paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final start = points.first.translate(0, -45);
    final end = points.last.translate(0, 48);
    final route = Path()
      ..moveTo(start.dx, start.dy)
      ..lineTo(points.first.dx, points.first.dy);
    final passed = Path()
      ..moveTo(start.dx, start.dy)
      ..lineTo(points.first.dx, points.first.dy);
    var reached = true;
    for (var i = 1; i < points.length; i++) {
      _join(route, points[i - 1], points[i]);
      reached = reached && completed[i - 1];
      if (reached) {
        _join(passed, points[i - 1], points[i]);
      }
    }
    route.lineTo(end.dx, end.dy);
    if (completed.every((done) => done)) passed.lineTo(end.dx, end.dy);
    canvas.drawPath(
        route,
        paint
          ..color = roadEdge
          ..strokeWidth = 16);
    canvas.drawPath(
        route,
        paint
          ..color = road
          ..strokeWidth = 12);
    canvas.drawPath(
        passed,
        paint
          ..color = accent.withValues(alpha: .7)
          ..strokeWidth = 6);
  }

  void _join(Path path, Offset from, Offset to) {
    if (wide && (to.dx - from.dx).abs() > 12) {
      final mid = (from.dx + to.dx) / 2;
      path.cubicTo(mid, from.dy, mid, to.dy, to.dx, to.dy);
    } else {
      final mid = (from.dy + to.dy) / 2;
      path.cubicTo(from.dx, mid, to.dx, mid, to.dx, to.dy);
    }
  }

  void _tree(Canvas canvas, Offset base, Color color, double size) {
    final paint = Paint()..color = color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: base, width: 2.5, height: 7),
        const Radius.circular(1),
      ),
      paint,
    );
    final crown = Path()
      ..moveTo(base.dx, base.dy - size - 3)
      ..lineTo(base.dx + size * .58, base.dy)
      ..lineTo(base.dx - size * .58, base.dy)
      ..close();
    canvas.drawPath(crown, paint);
  }

  @override
  bool shouldRepaint(covariant _TerrainPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.completed != completed ||
      oldDelegate.wide != wide ||
      oldDelegate.dark != dark ||
      oldDelegate.accent != accent;
}
