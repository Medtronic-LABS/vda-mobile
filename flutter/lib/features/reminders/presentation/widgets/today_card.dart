import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_texts.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_view.dart';
import 'package:sehat_saathi/features/reminders/presentation/widgets/medicines_ui.dart';

/// The progress card at the top of the reminder list (RemindersTab.tsx:283-315): today's count, the bar and the
/// streak. NEW DESIGN additions (Gaps 4 rows 6 and 33): a bigger count, the next dose, and a week strip.
class TodayCard extends StatelessWidget {
  const TodayCard({super.key, required this.texts, required this.progress, required this.nextDose});

  final MedicinesTexts texts;
  final MedicineReminderProgress progress;
  final ({LocalMedicineReminder reminder, String time})? nextDose;

  @override
  Widget build(BuildContext context) {
    final fraction = progress.scheduledToday > 0 ? progress.takenToday / progress.scheduledToday : 0.0;
    final next = nextDose;
    return MedCard(
      key: const Key('medicines-today-card'),
      padding: const EdgeInsets.all(18),
      borderColor: VdaColors.emerald500.withValues(alpha: 0.4),
      gradient: LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: [VdaColors.slate900, VdaColors.emerald950.withValues(alpha: 0.9), VdaColors.slate900],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      texts.todayProgress,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                        color: VdaColors.emerald300,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      key: const Key('medicines-today-count'),
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${progress.takenToday} / ${progress.scheduledToday}',
                            style: const TextStyle(fontSize: 34, height: 1.2, fontWeight: FontWeight.w900),
                          ),
                          TextSpan(text: ' ${texts.remindersCompleted}', style: MedStyles.secondary),
                        ],
                      ),
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: VdaColors.emerald500.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: VdaColors.emerald500.withValues(alpha: 0.4)),
                ),
                child: const Icon(LucideIcons.circleCheckBig, size: 28, color: VdaColors.emerald400),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Semantics(
            value: '${(fraction * 100).round()}%',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                key: const Key('medicines-progress-track'),
                height: 12,
                width: double.infinity,
                color: VdaColors.slate800,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: fraction.clamp(0.0, 1.0),
                  heightFactor: 1,
                  child: const DecoratedBox(
                    key: Key('medicines-progress-fill'),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [VdaColors.emerald500, VdaColors.teal400]),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (progress.currentStreakDays > 0) ...[
            const SizedBox(height: 14),
            Row(
              key: const Key('medicines-streak'),
              children: [
                const Icon(LucideIcons.flame, size: 22, color: VdaColors.amber400),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${progress.currentStreakDays} ${texts.streakDays}',
                    style: const TextStyle(
                      fontSize: 17,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: VdaColors.amber300,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (next != null) ...[
            const SizedBox(height: 14),
            _NextDose(texts: texts, reminder: next.reminder, time: next.time),
          ],
          if (progress.week.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              texts.thisWeek,
              style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w700, color: VdaColors.slate300),
            ),
            const SizedBox(height: 8),
            _WeekStrip(texts: texts, week: progress.week),
          ],
        ],
      ),
    );
  }
}

class _NextDose extends StatelessWidget {
  const _NextDose({required this.texts, required this.reminder, required this.time});

  final MedicinesTexts texts;
  final LocalMedicineReminder reminder;
  final String time;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('medicines-next-dose'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VdaColors.slate950.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VdaColors.slate700),
      ),
      child: Row(
        children: [
          DosePeriodBadge(period: dosePeriodOf(time), size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${texts.nextDose}: ${doseTimeLabel(time, texts.periods, hi: texts.hi)}',
                  style: const TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w700, color: Colors.white),
                ),
                Text(reminder.medicineName, style: MedStyles.secondary),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Seven circles, oldest day first, today last.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.texts, required this.week});

  final MedicinesTexts texts;
  final List<DayAdherence> week;

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const Key('medicines-week-strip'),
      children: [
        for (var i = 0; i < week.length; i++)
          Expanded(
            child: _DayCell(texts: texts, day: week[i], isToday: i == week.length - 1),
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.texts, required this.day, required this.isToday});

  final MedicinesTexts texts;
  final DayAdherence day;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final label = isToday ? texts.today : texts.weekdays[weekdayOfDateKey(day.date) - 1];
    final state = weekDayState(day, isToday: isToday);
    final count = '${day.taken}/${day.scheduled}';
    const countStyle = TextStyle(fontSize: 12, height: 1, fontWeight: FontWeight.w800);
    final (Color? fill, Color border, Widget inner) = switch (state) {
      WeekDayState.none => (
        null,
        VdaColors.slate700,
        const Icon(LucideIcons.minus, size: 16, color: VdaColors.slate600),
      ),
      WeekDayState.full => (
        VdaColors.emerald500,
        VdaColors.emerald500,
        const Icon(LucideIcons.check, size: 20, color: VdaColors.slate950),
      ),
      WeekDayState.partial => (
        VdaColors.amber400.withValues(alpha: 0.18),
        VdaColors.amber400,
        Text(count, style: countStyle.copyWith(color: VdaColors.amber200)),
      ),
      WeekDayState.missed => (null, VdaColors.red400, const Icon(LucideIcons.x, size: 18, color: VdaColors.red300)),
      WeekDayState.open => (
        null,
        VdaColors.emerald400,
        Text(count, style: countStyle.copyWith(color: VdaColors.emerald300)),
      ),
    };
    return Semantics(
      label: '$label: $count',
      excludeSemantics: true,
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.visible,
            softWrap: false,
            style: TextStyle(
              fontSize: 13,
              height: 1.2,
              fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
              color: isToday ? Colors.white : VdaColors.slate300,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            key: Key('week-day-${day.date}-${state.name}'),
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
              border: Border.all(color: border, width: 2),
            ),
            child: inner,
          ),
        ],
      ),
    );
  }
}
