import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';

/// Colors of the home page scenery, for day and night.
class SceneryColors {
  final Color skyTop;
  final Color skyBottom;
  final Color sun;
  final Color mountain;
  final Color snow;
  final Color hill;
  final Color ground;
  final Color tree;
  final Color blossom;
  final Color cloud;
  final Color trail;
  final Color title;

  const SceneryColors._({
    required this.skyTop,
    required this.skyBottom,
    required this.sun,
    required this.mountain,
    required this.snow,
    required this.hill,
    required this.ground,
    required this.tree,
    required this.blossom,
    required this.cloud,
    required this.trail,
    required this.title,
  });

  static const _day = SceneryColors._(
    skyTop: Color(0xFFFFD3DA),
    skyBottom: Color(0xFFFFF6F1),
    sun: Color(0xFFF0627C),
    mountain: Color(0xFFA585B4),
    snow: Color(0xFFFFFDFC),
    hill: Color(0xFFE9A9BB),
    ground: Color(0xFFD98AA2),
    tree: Color(0xFFC65A7B),
    blossom: Color(0xFFF3B5C6),
    cloud: Color(0xD9FFFFFF),
    trail: Colors.white,
    title: Color(0xFF4A1D3A),
  );

  static const _night = SceneryColors._(
    skyTop: Color(0xFF1D1428),
    skyBottom: Color(0xFF573049),
    sun: Color(0xFFFFE6C0),
    mountain: Color(0xFF55416E),
    snow: Color(0xFFD5CBE2),
    hill: Color(0xFF4A2A3C),
    ground: Color(0xFF38202E),
    tree: Color(0xFF8A3F5C),
    blossom: Color(0xFFA9607B),
    cloud: Color(0x26FFFFFF),
    trail: Color(0xFFB9A6C9),
    title: Color(0xFFFFE9EF),
  );

  static SceneryColors of(BuildContext context) =>
      AppColors.isDark(context) ? _night : _day;
}

/// Where the mountain stands. The painter and the lesson stops share it, so
/// the stops always sit on the slope.
@immutable
class MountainShape {
  final double centerX;
  final double top;
  final double base;

  /// How far a stop may sit from the middle of the mountain.
  final double maxSway;

  const MountainShape({
    required this.centerX,
    required this.top,
    required this.base,
    required this.maxSway,
  });

  double get height => base - top;

  /// Half the mountain's width at [t], from 0 at the peak to 1 at the foot.
  double halfWidth(double t) =>
      height * 1.3 * (0.09 + 0.91 * math.pow(t, 1.55));

  /// [count] points winding from the foot to the peak.
  List<Offset> stops(int count) => [
        for (var i = 0; i < count; i++)
          if (i == count - 1)
            Offset(centerX, top + height * 0.06)
          else
            _stop(0.93 - 0.87 * i / (count - 1), i.isEven ? -1 : 1),
      ];

  Offset _stop(double t, int side) => Offset(
        centerX +
            side * math.min(halfWidth(t) * 0.5, math.min(maxSway, height * .2)),
        top + height * t,
      );

  @override
  bool operator ==(Object other) =>
      other is MountainShape &&
      other.centerX == centerX &&
      other.top == top &&
      other.base == base &&
      other.maxSway == maxSway;

  @override
  int get hashCode => Object.hash(centerX, top, base, maxSway);
}

/// Mount Fuji among cherry trees, with a trail through [stopCount] stops.
class MountainSceneryPainter extends CustomPainter {
  final MountainShape shape;
  final SceneryColors colors;
  final int stopCount;

  const MountainSceneryPainter({
    required this.shape,
    required this.colors,
    required this.stopCount,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final h = shape.height;
    final x = shape.centerX;

    canvas.drawCircle(Offset(x - h * 0.34, shape.top + h * 0.07), h * 0.135,
        Paint()..color = colors.sun);
    _cloud(canvas, Offset(x - h * 0.7, shape.top + h * 0.2), h * 0.0017);
    _cloud(canvas, Offset(x + h * 0.36, shape.top + h * 0.02), h * 0.0019);
    _mountain(canvas);
    _cloud(canvas, Offset(x + h * 0.5, shape.top + h * 0.38), h * 0.0014);
    _hill(canvas, size, shape.base - h * 0.02, h * 0.018, colors.hill);
    _hill(canvas, size, shape.base + (size.height - shape.base) * 0.5,
        h * 0.012, colors.ground);
    for (final (dx, scale, color) in [
      (-0.62, 1.0, colors.blossom),
      (-0.47, 1.4, colors.tree),
      (-0.34, 1.1, colors.blossom),
      (0.42, 1.6, colors.tree),
      (0.56, 1.2, colors.blossom),
    ]) {
      _tree(canvas, Offset(x + dx * h, shape.base + h * 0.045),
          scale * h * 0.0017, color);
    }
    if (stopCount > 1) _trail(canvas);
    _petals(canvas, size);
  }

  void _mountain(Canvas canvas) {
    const steps = 24;
    const snowSteps = 7;
    Offset edge(int i, int side) {
      final t = i / steps;
      return Offset(shape.centerX + side * shape.halfWidth(t),
          shape.top + shape.height * t);
    }

    canvas.drawPath(
      Path()
        ..addPolygon([
          for (var i = 0; i <= steps; i++) edge(i, -1),
          for (var i = steps; i >= 0; i--) edge(i, 1),
        ], true),
      Paint()..color = colors.mountain,
    );
    final left = edge(snowSteps, -1);
    final right = edge(snowSteps, 1);
    canvas.drawPath(
      Path()
        ..addPolygon([
          for (var i = 0; i <= snowSteps; i++) edge(i, -1),
          for (var i = 1; i < 9; i++)
            Offset(left.dx + (right.dx - left.dx) * i / 9,
                left.dy + shape.height * (i.isOdd ? 0.045 : -0.03)),
          for (var i = snowSteps; i >= 0; i--) edge(i, 1),
        ], true),
      Paint()..color = colors.snow,
    );
  }

  void _trail(Canvas canvas) {
    final stops = shape.stops(stopCount);
    final path = Path()..moveTo(stops.first.dx, stops.first.dy);
    for (var i = 1; i < stops.length; i++) {
      final from = stops[i - 1];
      final to = stops[i];
      final middle = (from.dy + to.dy) / 2;
      path.cubicTo(from.dx, middle, to.dx, middle, to.dx, to.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = colors.trail
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 8,
    );
    final dot = Paint()..color = AppColors.learningAction;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 13) {
        final point = metric.getTangentForOffset(d)?.position;
        if (point != null) canvas.drawCircle(point, 1.5, dot);
      }
    }
  }

  void _hill(Canvas canvas, Size size, double y, double wave, Color color) {
    final path = Path()..moveTo(0, size.height);
    for (var x = 0.0; x <= size.width + 12; x += 12) {
      path.lineTo(x, y + math.sin(x / 170) * wave);
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _cloud(Canvas canvas, Offset at, double scale) {
    // One path, so the overlaps of a see-through cloud do not show.
    final path = Path()..fillType = PathFillType.nonZero;
    for (final (dx, dy, rx, ry) in const [
      (0.0, 0.0, 70.0, 16.0),
      (-20.0, -12.0, 34.0, 18.0),
      (22.0, -16.0, 28.0, 20.0),
    ]) {
      path.addOval(Rect.fromCenter(
        center: at + Offset(dx, dy) * scale,
        width: rx * 2 * scale,
        height: ry * 2 * scale,
      ));
    }
    canvas.drawPath(path, Paint()..color = colors.cloud);
  }

  void _tree(Canvas canvas, Offset foot, double scale, Color color) {
    canvas.drawRect(
      Rect.fromLTWH(
          foot.dx - 3 * scale, foot.dy - 14 * scale, 6 * scale, 16 * scale),
      Paint()..color = const Color(0xFF7A4A58),
    );
    final leaves = Paint()..color = color;
    canvas
      ..drawCircle(foot + Offset(0, -30 * scale), 20 * scale, leaves)
      ..drawCircle(foot + Offset(-14 * scale, -20 * scale), 13 * scale, leaves)
      ..drawCircle(foot + Offset(14 * scale, -20 * scale), 13 * scale, leaves);
  }

  void _petals(Canvas canvas, Size size) {
    final random = math.Random(6);
    final petal = Path()
      ..cubicTo(6, -8, 14, -6, 14, 0)
      ..cubicTo(14, 6, 6, 8, 0, 0);
    for (var i = 0; i < 14; i++) {
      canvas
        ..save()
        ..translate(
            random.nextDouble() * size.width, random.nextDouble() * shape.base)
        ..rotate(random.nextDouble() * math.pi * 2)
        ..scale(0.5 + random.nextDouble() * 0.5);
      canvas.drawPath(
          petal, Paint()..color = colors.blossom.withValues(alpha: 0.75));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(MountainSceneryPainter oldDelegate) =>
      oldDelegate.shape != shape ||
      oldDelegate.colors != colors ||
      oldDelegate.stopCount != stopCount;
}
