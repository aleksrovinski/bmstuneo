import 'package:flutter/material.dart';

import 'package:provider/provider.dart';
import '../models/homework_note.dart';
import '../models/schedule_lesson.dart';
import '../providers/homework_provider.dart';
import '../screens/campus_map_screen.dart';
import 'homework_sheet.dart';
import 'teacher_details_sheet.dart';
import '../l10n/l10n.dart';

class PairCard extends StatelessWidget {
  final ScheduleLesson lesson;
  final bool isCurrent;
  final VoidCallback? onDelete;

  /// Hides this LKS pair from the schedule, home screen and widget.
  final VoidCallback? onHide;

  /// Opens the form to change this pair (an LKS pair is changed on this device only).
  final VoidCallback? onEdit;

  /// Shows an edited LKS pair as LKS has it again.
  final VoidCallback? onReset;

  /// Set for a pair the student hid: the card is dimmed and offers to bring it back.
  final VoidCallback? onRestore;

  /// The day this pair takes place; homework due at it is shown on the card.
  final DateTime? date;

  const PairCard({
    super.key,
    required this.lesson,
    this.isCurrent = false,
    this.onDelete,
    this.onHide,
    this.onEdit,
    this.onReset,
    this.onRestore,
    this.date,
  });

  Color _getTypeColor(String type) {
    switch (type.toLowerCase()) {
      case 'lecture':
      case 'лекция':
        return const Color(0xFF3B82F6); // Blue
      case 'seminar':
      case 'семинар':
        return const Color(0xFF10B981); // Emerald Green
      case 'lab':
      case 'лабораторная':
      case 'лабораторная работа':
        return const Color(0xFFF59E0B); // Amber
      case 'military':
      case 'военная кафедра':
      case 'вк':
        return const Color(0xFF15803D); // Forest Green
      case 'elective':
      case 'факультатив':
        return const Color(0xFF0EA5E9); // Sky Blue
      case 'consultation':
      case 'консультация':
        return const Color(0xFFE11D48); // Rose
      default:
        return const Color(0xFF8B5CF6); // Purple
    }
  }

  /// The "⋮" menu: (label, icon, action, destructive).
  List<(String, IconData, VoidCallback, bool)> get _menuActions => [
        if (onEdit != null) (tr('Изменить'), Icons.edit_outlined, onEdit!, false),
        if (lesson.isEdited && onReset != null) (tr('Вернуть как в ЛКС'), Icons.restore_rounded, onReset!, false),
        if (!lesson.isCustom && onHide != null) (tr('Скрыть пару'), Icons.visibility_off_outlined, onHide!, false),
        if (lesson.isCustom && onDelete != null) (tr('Удалить'), Icons.delete_outline_rounded, onDelete!, true),
      ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final typeColor = _getTypeColor(lesson.actType);
    final hasTeachers = lesson.teachers.isNotEmpty;
    final weekSuffix = lesson.isEveryWeek ? '' : ' · ${lesson.weekTitle}';
    // An audience LKS placed on a campus map: tapping it opens the map
    final mapped = lesson.audiences.where((a) => a.mapBuilding != null).firstOrNull;

    HomeworkProvider? homework;
    try {
      homework = context.watch<HomeworkProvider>();
    } on ProviderNotFoundException {
      // Isolated widget tests and screens without homework
    }
    final day = date;
    final dueHere = (homework == null || day == null)
        ? const <HomeworkNote>[]
        : homework.pendingFor(lesson.disciplineTitle).where((n) => n.isFor(lesson, day)).toList();

    final card = Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isCurrent ? scheme.primaryContainer.withValues(alpha: 0.55) : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: isCurrent ? Border.all(color: scheme.primary, width: 1.5) : null,
      ),
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Time column: pair number, start and end
            SizedBox(
              width: 50,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lesson.time > 0 ? tr('{0} пара', [lesson.time]) : tr('Своя'),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isCurrent ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    lesson.startTime,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: scheme.onSurface),
                  ),
                  Text(lesson.endTime, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            // Lesson type as a colored rail
            Container(
              width: 3,
              margin: const EdgeInsets.only(right: 12),
              decoration: BoxDecoration(color: typeColor, borderRadius: BorderRadius.circular(2)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lesson.disciplineTitle,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: scheme.onSurface, height: 1.25),
                  ),
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: lesson.actTypeTitle,
                          style: TextStyle(color: typeColor, fontWeight: FontWeight.w700),
                        ),
                        if (lesson.subgroupLabel != null)
                          TextSpan(
                            text: ' · ${lesson.subgroupLabel}',
                            style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700),
                          ),
                        const TextSpan(text: ' · '),
                        if (mapped == null)
                          TextSpan(text: lesson.audiencesFormatted)
                        else
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => CampusMapScreen.openFor(context, mapped),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.place_outlined, size: 14, color: scheme.primary),
                                  const SizedBox(width: 1),
                                  Flexible(
                                    child: Text(
                                      lesson.audiencesFormatted,
                                      style: TextStyle(fontSize: 12.5, color: scheme.primary, fontWeight: FontWeight.w600),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (weekSuffix.isNotEmpty) TextSpan(text: weekSuffix),
                      ],
                    ),
                    style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (hasTeachers) ...[
                    const SizedBox(height: 2),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => TeacherDetailsSheet.show(
                        context,
                        teachers: lesson.teachers,
                        disciplineTitle: lesson.disciplineTitle,
                        actTypeTitle: lesson.actTypeTitle,
                        audiences: lesson.audiencesFormatted,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          lesson.teachersFormatted,
                          style: TextStyle(fontSize: 12.5, color: scheme.primary, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  if (lesson.isEdited)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          Icon(Icons.edit_note_rounded, size: 14, color: scheme.tertiary),
                          const SizedBox(width: 4),
                          Text(tr('Изменено вами'), style: TextStyle(fontSize: 11.5, color: scheme.tertiary, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  if (lesson.isStream && lesson.streamName != null)
                    Text(
                      tr('Поток: {0}', [lesson.streamName]),
                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  for (final note in dueHere)
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => HomeworkSheet.show(context, existing: note),
                      child: Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: scheme.tertiaryContainer.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.assignment_rounded, size: 15, color: scheme.onTertiaryContainer),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                tr('ДЗ: {0}', [note.text]),
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: scheme.onTertiaryContainer),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Column(
              children: [
                if (homework != null)
                  IconButton(
                    onPressed: () => HomeworkSheet.show(context, disciplineTitle: lesson.disciplineTitle),
                    tooltip: tr('Записать домашнее задание'),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.add_task_rounded, size: 20, color: scheme.onSurfaceVariant),
                  ),
                if (onRestore != null)
                  IconButton(
                    onPressed: onRestore,
                    tooltip: tr('Вернуть пару'),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.visibility_outlined, size: 20, color: scheme.primary),
                  )
                else if (_menuActions.isNotEmpty)
                  PopupMenuButton<VoidCallback>(
                    tooltip: tr('Действия с парой'),
                    icon: Icon(Icons.more_vert_rounded, size: 20, color: scheme.onSurfaceVariant),
                    style: IconButton.styleFrom(visualDensity: VisualDensity.compact),
                    onSelected: (action) => action(),
                    itemBuilder: (context) => [
                      for (final (label, icon, action, destructive) in _menuActions)
                        PopupMenuItem(
                          value: action,
                          child: Row(
                            children: [
                              Icon(icon, size: 20, color: destructive ? scheme.error : scheme.onSurfaceVariant),
                              const SizedBox(width: 12),
                              // Menus are at most 280 px wide: long labels wrap instead of overflowing
                              Flexible(child: Text(label, style: TextStyle(color: destructive ? scheme.error : null))),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    // A hidden pair stays readable but clearly set aside
    return onRestore == null ? card : Opacity(opacity: 0.55, child: card);
  }
}
