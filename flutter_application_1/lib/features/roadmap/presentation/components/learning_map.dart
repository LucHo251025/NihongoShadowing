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
    this.progress,
  });

  final String title;
  final String? subtitle;
  final String? milestoneLabel;
  final IconData icon;
  final LessonStatus status;
  final VoidCallback? onTap;
  final double? progress;
}

class LearningMap extends StatelessWidget {
  const LearningMap({super.key, required this.stops});

  final List<MapStop> stops;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= stops.length * 155 &&
          constraints.maxWidth >= 560 &&
          MediaQuery.textScalerOf(context).scale(14) < 19;
      final nodes = [
        for (final (index, stop) in stops.indexed)
          _Waypoint(
            stop: stop,
            number: index + 1,
            horizontal: wide,
            hasPrevious: index > 0,
            hasNext: index < stops.length - 1,
            previousDone:
                index > 0 && stops[index - 1].status == LessonStatus.completed,
          ),
      ];
      return wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final node in nodes) Expanded(child: node)],
            )
          : Column(children: nodes);
    });
  }
}

class _Waypoint extends StatelessWidget {
  const _Waypoint({
    required this.stop,
    required this.number,
    required this.horizontal,
    required this.hasPrevious,
    required this.hasNext,
    required this.previousDone,
  });

  final MapStop stop;
  final int number;
  final bool horizontal;
  final bool hasPrevious;
  final bool hasNext;
  final bool previousDone;

  static const completed = Color(0xFF93415E);
  static const inactive = Color(0xFFEEDAE2);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = stop.status == LessonStatus.inProgress;
    final done = stop.status == LessonStatus.completed;
    final accent = active ? theme.colorScheme.primary : completed;
    final marker = Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active
            ? accent
            : done
                ? const Color(0xFFF5DFE8)
                : const Color(0xFFFCF6F8),
        border: Border.all(color: active || done ? accent : inactive, width: 2),
      ),
      child: Icon(
        done
            ? Icons.check_rounded
            : active
                ? stop.icon
                : Icons.lock_outline,
        size: 20,
        color: active
            ? Colors.white
            : done
                ? completed
                : const Color(0xFF826875),
      ),
    );
    final label =
        stop.milestoneLabel ?? 'UNIT ${number.toString().padLeft(2, '0')}';
    final card = Ink(
      decoration: BoxDecoration(
        color: active ? const Color(0xFFFFEEF3) : const Color(0xFFFFFAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: active ? accent : inactive),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: active ? accent : completed,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                )),
            const SizedBox(height: 4),
            Text(stop.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w800,
                )),
            const SizedBox(height: 6),
            Text(
              stop.subtitle ??
                  (done
                      ? 'Đã hoàn thành'
                      : active
                          ? 'Có thể học'
                          : 'Chưa mở'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: active
                    ? const Color(0xFF8D3052)
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (stop.progress case final progress? when active) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                borderRadius: BorderRadius.circular(8),
                color: accent,
                backgroundColor: const Color(0xFFF3CAD8),
              ),
            ],
          ],
        ),
      ),
    );
    final incoming = previousDone ? completed : inactive;
    final outgoing = done ? completed : inactive;
    final path = horizontal
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                    child: ColoredBox(
                  color: hasPrevious ? incoming : Colors.transparent,
                  child: const SizedBox(height: 3),
                )),
                marker,
                Expanded(
                    child: ColoredBox(
                  color: hasNext ? outgoing : Colors.transparent,
                  child: const SizedBox(height: 3),
                )),
              ]),
              Padding(
                  padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: card),
            ],
          )
        : Stack(
            children: [
              if (hasPrevious)
                Positioned(
                    left: 20,
                    top: 0,
                    height: 22,
                    width: 3,
                    child: ColoredBox(color: incoming)),
              if (hasNext)
                Positioned(
                    left: 20,
                    top: 22,
                    bottom: 0,
                    width: 3,
                    child: ColoredBox(color: outgoing)),
              Padding(
                padding: const EdgeInsets.only(bottom: 12, top: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    marker,
                    const SizedBox(width: 12),
                    Expanded(child: card)
                  ],
                ),
              ),
            ],
          );
    return Semantics(
      button: stop.onTap != null,
      child: InkWell(
        onTap: stop.onTap,
        borderRadius: BorderRadius.circular(16),
        child: path,
      ),
    );
  }
}
