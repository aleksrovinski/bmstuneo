import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/discipline_progress.dart';
import '../../providers/progress_provider.dart';
import '../../l10n/l10n.dart';

class EventDetailModal {
  // Lets the student fix a status LKS hasn't updated yet; stored on this device only
  static Widget _buildManualMarkSection(BuildContext ctx, ControlEvent e) {
    final theme = Theme.of(ctx);
    ProgressProvider? prog;
    try {
      prog = Provider.of<ProgressProvider>(ctx, listen: false);
    } catch (_) {
      return const SizedBox.shrink(); // No provider above (isolated widget tests)
    }
    final original = e.lksOriginal ?? e;

    void choose(ManualMark? mark) {
      prog!.setManualMark(original, mark);
      Navigator.of(ctx).pop();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.edit_rounded, size: 16, color: theme.colorScheme.primary),
            const SizedBox(width: 6),
            Text(
              tr('Моя отметка'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: theme.colorScheme.onSurface),
            ),
            const Spacer(),
            if (e.manualMark != null)
              Flexible(
                child: Text(
                  tr('в ЛКС: {0}', [original.shortBadgeText]),
                  style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: Text(tr('Как в ЛКС')),
              selected: e.manualMark == null,
              onSelected: (_) => choose(null),
            ),
            for (final mark in ManualMark.values)
              ChoiceChip(
                label: Text(mark.title),
                selected: e.manualMark == mark,
                onSelected: (_) => choose(mark),
              ),
          ],
        ),
      ],
    );
  }

  static void show(BuildContext context, ControlEvent e) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Title and Type
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: e.statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      e.statusIcon,
                      color: e.statusColor,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.title,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          e.disciplineTitle,
                          style: TextStyle(
                            fontSize: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Prominent Status Explanation Banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: e.statusColor.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: e.statusColor.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Icon(e.statusIcon, color: e.statusColor, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.statusHeadline,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: e.statusColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            e.statusSubtitle,
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              if (e.canMarkManually) ...[
                const SizedBox(height: 14),
                _buildManualMarkSection(ctx, e),
              ],

              const SizedBox(height: 16),
              const Divider(height: 1, thickness: 0.5),
              const SizedBox(height: 12),

              // Parameter Rows
              _buildModalRow(
                tr('Неделя семестра'),
                tr('Неделя {0}', [e.week]),
                context: context,
              ),
              _buildModalRow(
                tr('Статус задания'),
                e.statusTitle,
                badgeColor: e.statusColor,
                badgeIcon: e.statusIcon,
                context: context,
              ),

              if (e.passStatusTitle != null)
                _buildModalRow(
                  tr('Сроки сдачи'),
                  e.passStatusTitle!,
                  badgeColor: e.passStatus == 'late'
                      ? theme.colorScheme.error
                      : const Color(0xFF10B981),
                  context: context,
                ),

              if (e.type == 'М' && e.points != null) ...[
                _buildModalRow(
                  tr('Количество баллов'),
                  tr('{0} из {1} б.', [e.value ?? tr('Не выставлено'), e.points?['point_all'] ?? 60]),
                  context: context,
                ),
                if (e.points?['point_3'] != null)
                  _buildModalRow(
                    tr('Пороги оценок'),
                    tr('«3» от {0} б.  |  «4» от {1} б.  |  «5» от {2} б.', [e.points!['point_3'], e.points!['point_4'], e.points!['point_5']]),
                    context: context,
                  ),
              ] else if (e.value != null && e.value.toString().isNotEmpty) ...[
                _buildModalRow(
                  tr('Процент выполнения'),
                  '${e.value}%',
                  context: context,
                ),
              ],

              if (e.formattedSetDate != null)
                _buildModalRow(
                  tr('Время выставления'),
                  e.formattedSetDate!,
                  context: context,
                ),

              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonal(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(tr('Закрыть')),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static Widget _buildModalRow(
    String label,
    String value, {
    Color? badgeColor,
    IconData? badgeIcon,
    required BuildContext context,
  }) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (badgeColor != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: badgeColor, width: 0.8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (badgeIcon != null) ...[
                    Icon(badgeIcon, size: 12, color: badgeColor),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: badgeColor,
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
