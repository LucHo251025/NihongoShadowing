import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';
import 'package:flutter_application_1/features/shadowing/services/pronunciation_api.dart';

/// Average accuracy per week, as columns from 0 to 100.
class WeeklyAccuracyChart extends StatelessWidget {
  static const _plotHeight = 120.0;
  static const _axisWidth = 32.0;

  final List<PronunciationWeek> weeks;

  const WeeklyAccuracyChart({super.key, required this.weeks});

  static String _day(DateTime date) => '${date.day}/${date.month}';

  @override
  Widget build(BuildContext context) {
    final labelStyle =
        TextStyle(fontSize: 11, color: AppColors.secondaryText(context));
    final lastPracticed = weeks.lastIndexWhere((week) => week.accuracy != null);

    // Room above 100 for the value on the last column.
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final tick in const [0, 50, 100])
            Positioned(
              left: 0,
              right: 0,
              top: _plotHeight * (1 - tick / 100) - 8,
              height: 16,
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    SizedBox(
                        width: _axisWidth,
                        child: Text('$tick', style: labelStyle)),
                    Expanded(
                      child: Container(
                          height: 1, color: AppColors.border(context)),
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: _axisWidth),
            child: Row(
              children: [
                for (final (index, week) in weeks.indexed)
                  Expanded(
                    child: _WeekColumn(
                      week: week,
                      showValue: index == lastPracticed,
                      labelStyle: labelStyle,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekColumn extends StatelessWidget {
  final PronunciationWeek week;
  final bool showValue;
  final TextStyle labelStyle;

  const _WeekColumn({
    required this.week,
    required this.showValue,
    required this.labelStyle,
  });

  @override
  Widget build(BuildContext context) {
    final accuracy = week.accuracy;
    final day = WeeklyAccuracyChart._day(week.start);
    return Tooltip(
      message: accuracy == null
          ? 'Tuần từ $day: chưa luyện'
          : 'Tuần từ $day: đúng $accuracy%, ${week.attempts} lần đọc',
      triggerMode: TooltipTriggerMode.tap,
      child: ExcludeSemantics(
        child: ColoredBox(
          color: Colors.transparent, // the whole slot answers taps
          child: Column(
            children: [
              SizedBox(
                height: WeeklyAccuracyChart._plotHeight,
                child: accuracy == null
                    ? null
                    : Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.bottomCenter,
                        children: [
                          Container(
                            width: 22,
                            height: WeeklyAccuracyChart._plotHeight *
                                accuracy /
                                100,
                            decoration: BoxDecoration(
                              color: AppColors.isDark(context)
                                  ? AppColors.learningAccent
                                  : AppColors.learningAction,
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4)),
                            ),
                          ),
                          if (showValue)
                            Positioned(
                              bottom: WeeklyAccuracyChart._plotHeight *
                                      accuracy /
                                      100 +
                                  3,
                              child: Text(
                                '$accuracy',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryText(context),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 8),
              FittedBox(
                  fit: BoxFit.scaleDown, child: Text(day, style: labelStyle)),
            ],
          ),
        ),
      ),
    );
  }
}
