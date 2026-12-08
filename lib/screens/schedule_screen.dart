import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/schedule_lesson.dart';
import '../providers/auth_provider.dart';
import '../providers/schedule_provider.dart';
import '../services/bmstu_groups_catalog.dart';
import '../widgets/pair_card.dart';
import '../widgets/group_picker_sheet.dart';
import '../widgets/add_custom_lesson_sheet.dart';
import '../widgets/offline_status_banner.dart';
import 'teacher_schedule_screen.dart';
import '../constants/moscow_time.dart';
import '../l10n/l10n.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  static List<String> get daysShort => [tr('ПН'), tr('ВТ'), tr('СР'), tr('ЧТ'), tr('ПТ'), tr('СБ')];
  static List<String> get daysFull => [
    tr('Понедельник'),
    tr('Вторник'),
    tr('Среда'),
    tr('Четверг'),
    tr('Пятница'),
    tr('Суббота'),
  ];

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  late final PageController _dayPageController;

  /// Another group the student is looking at; the primary group stays as it is.
  ScheduleProvider? _browse;

  /// Hidden pairs are listed (dimmed, with "Вернуть") under the day's pairs.
  bool _showHidden = false;

  @override
  void initState() {
    super.initState();
    final initialDay = context.read<ScheduleProvider>().selectedDay;
    _dayPageController =
        PageController(initialPage: (initialDay - 1).clamp(0, 5));
  }

  @override
  void dispose() {
    _dayPageController.dispose();
    _browse?.dispose();
    super.dispose();
  }

  void _onBrowseChanged() {
    if (mounted) setState(() {});
  }

  void _stopBrowsing() {
    final browse = _browse;
    if (browse == null) return;
    setState(() => _browse = null);
    browse.removeListener(_onBrowseChanged);
    browse.dispose();
  }

  Future<void> _openAddCustomLesson(BuildContext context) async {
    final sched = context.read<ScheduleProvider>();
    final newLesson = await AddCustomLessonSheet.show(
      context,
      initialDay: sched.selectedDay,
    );

    if (newLesson != null && context.mounted) {
      await sched.addCustomLesson(newLesson);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('Занятие "{0}" добавлено!', [newLesson.disciplineTitle])),
            backgroundColor: Theme.of(context).colorScheme.primary,
          ),
        );
      }
    }
  }

  /// Opens the pair in the form; an LKS pair is changed on this device only.
  Future<void> _editLesson(ScheduleProvider sched, ScheduleLesson lesson) async {
    final edited = await AddCustomLessonSheet.show(context, existing: lesson);
    if (edited == null || !mounted) return;
    await sched.editLesson(lesson, edited);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(tr('«{0}» сохранена', [edited.disciplineTitle]))));
  }

  Future<void> _resetLesson(ScheduleProvider sched, ScheduleLesson lesson) async {
    await sched.resetLesson(lesson);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(tr('Пара снова как в ЛКС'))));
  }

  /// Hides an LKS pair right away; the snackbar offers to undo it.
  Future<void> _hideLesson(ScheduleProvider sched, ScheduleLesson lesson) async {
    await sched.hideLesson(lesson);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(tr('«{0}» скрыта. Вернуть можно внизу дня или в настройках', [lesson.disciplineTitle])),
        action: SnackBarAction(label: tr('Отменить'), onPressed: () => sched.unhideLesson(lesson)),
      ),
    );
  }

  Future<void> _confirmDeleteLesson(
      BuildContext context, ScheduleLesson lesson) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Удалить занятие?')),
        content: Text(
            tr('Вы действительно хотите удалить занятие "{0}"?', [lesson.disciplineTitle])),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('Отмена')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(tr('Удалить')),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted && lesson.id != null) {
      await context.read<ScheduleProvider>().deleteCustomLesson(lesson.id!);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Занятие удалено'))),
        );
      }
    }
  }

  /// Opens another group for viewing only: home, widget and notifications keep
  /// following the primary group (changed in settings or with «Сделать основной»).
  void _pickGroup(BuildContext context, String currentGroupTitle) {
    final auth = context.read<AuthProvider>();
    final primary = context.read<ScheduleProvider>();
    GroupPickerSheet.show(context, currentGroupTitle: currentGroupTitle).then((group) {
      if (group == null || !mounted) return;
      _stopBrowsing();
      if (group.uuid == auth.currentGroupUuid) return;
      final browse = ScheduleProvider(apiService: primary.apiService, isPrimary: false)
        ..setSelectedDay(primary.selectedDay)
        ..setSelectedWeekFilter(primary.selectedWeekFilter)
        ..addListener(_onBrowseChanged);
      setState(() => _browse = browse);
      browse.loadSchedule(groupUuid: group.uuid, groupTitle: group.title);
    });
  }

  Future<void> _makeBrowsedPrimary() async {
    final browse = _browse;
    if (browse == null) return;
    final auth = context.read<AuthProvider>();
    if (browse.hasSubgroups) {
      await ScheduleProvider.saveSubgroupForGroup(browse.currentGroupUuid, browse.effectiveSubgroup);
    }
    await auth.setPrimaryGroup(GroupItem(title: browse.currentGroupTitle, uuid: browse.currentGroupUuid));
    if (!mounted) return;
    _stopBrowsing();
  }

  void _selectDay(ScheduleProvider sched, int index) {
    sched.setSelectedDay(index + 1);
    _dayPageController.animateToPage(index, duration: const Duration(milliseconds: 250), curve: Curves.easeInOut);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final auth = context.watch<AuthProvider>();
    final primary = context.watch<ScheduleProvider>();
    final browse = _browse;
    final sched = browse ?? primary;

    final currentGroupTitle = sched.currentGroupTitle.isNotEmpty ? sched.currentGroupTitle : auth.currentGroupTitle;

    final now = MoscowTime.now();
    final week = sched.currentWeek;
    final isCurrentNumerator = week?.isNumerator ?? true;
    // Dates under the day names; on Sunday the strip already shows the coming week
    final monday = now.mondayOfWeek.plusDays(now.weekday == DateTime.sunday ? 7 : 0);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: InkWell(
          onTap: () => _pickGroup(context, currentGroupTitle),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(currentGroupTitle, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    Icon(Icons.expand_more_rounded, size: 22, color: scheme.onSurfaceVariant),
                  ],
                ),
                Text(
                  week == null
                      ? tr('Расписание')
                      : tr('{0} неделя · {1}', [week.weekNumber, isCurrentNumerator ? tr('числитель') : tr('знаменатель')]),
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_search_rounded),
            tooltip: tr('Расписание преподавателя'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const TeacherScheduleScreen()),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      // Own lessons belong to the primary schedule
      floatingActionButton: browse != null
          ? null
          : FloatingActionButton(
              onPressed: () => _openAddCustomLesson(context),
              tooltip: tr('Добавить своё занятие'),
              child: const Icon(Icons.add_rounded),
            ),
      body: Column(
        children: [
          if (browse != null)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Просмотр группы {0}. Главная, виджет и уведомления — по основной группе {1}.', [browse.currentGroupTitle, auth.currentGroupTitle]),
                    style: TextStyle(fontSize: 12.5, color: scheme.onSecondaryContainer),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(onPressed: _makeBrowsedPrimary, child: Text(tr('Сделать основной'))),
                      TextButton(onPressed: _stopBrowsing, child: Text(tr('К {0}', [auth.currentGroupTitle]))),
                    ],
                  ),
                ],
              ),
            ),
          if (sched.syncStatus != null && !sched.syncStatus!.isLive)
            OfflineStatusBanner(
              message: sched.syncStatus?.message,
              lastUpdated: sched.syncStatus?.lastUpdated,
              onRetry: sched.isLoading ? null : () => sched.refresh(),
            ),

          // Week filter
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                segments: [
                  ButtonSegment(value: 'current', label: Text(tr('Текущая'), maxLines: 1, softWrap: false)),
                  ButtonSegment(value: 'numerator', label: Text(tr('Числ.'))),
                  ButtonSegment(value: 'denominator', label: Text(tr('Знам.'))),
                  ButtonSegment(value: 'all', label: Text(tr('Все'))),
                ],
                selected: {sched.selectedWeekFilter},
                onSelectionChanged: (selection) => sched.setSelectedWeekFilter(selection.first),
              ),
            ),
          ),

          if (sched.hasSubgroups)
            _SubgroupBar(
              subgroupCount: sched.subgroupCount,
              selectedSubgroup: sched.effectiveSubgroup,
              onChanged: sched.setSelectedSubgroup,
            ),

          // Day strip: weekday and date, today marked by color
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: List.generate(6, (index) {
                final dayNum = index + 1;
                final isSelected = sched.selectedDay == dayNum;
                final date = monday.plusDays(index);
                final isToday = date.year == now.year && date.month == now.month && date.day == now.day;
                final foreground = isSelected ? scheme.onPrimary : (isToday ? scheme.primary : scheme.onSurface);

                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: isSelected,
                    label: '${ScheduleScreen.daysFull[index]}, ${date.day}${isToday ? tr(', сегодня') : ''}',
                    excludeSemantics: true,
                    child: GestureDetector(
                      onTap: () => _selectDay(sched, index),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: isSelected ? scheme.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            Text(
                              ScheduleScreen.daysShort[index],
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isSelected ? scheme.onPrimary.withValues(alpha: 0.85) : scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${date.day}',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: foreground),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 4),

          // Days, swipeable
          Expanded(
            child: sched.isLoading && sched.allLessons.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : PageView.builder(
                    controller: _dayPageController,
                    itemCount: 6,
                    onPageChanged: (index) => sched.setSelectedDay(index + 1),
                    itemBuilder: (context, index) {
                      final dayLessons = sched.getLessonsForDay(index + 1, sched.selectedWeekFilter);
                      final hiddenLessons = sched.hiddenLessonsForDay(index + 1, sched.selectedWeekFilter);
                      final hiddenToggle = hiddenLessons.isEmpty
                          ? null
                          : Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: () => setState(() => _showHidden = !_showHidden),
                                  icon: Icon(_showHidden ? Icons.expand_less_rounded : Icons.visibility_off_outlined, size: 18),
                                  label: Text(_showHidden
                                      ? tr('Свернуть скрытые пары')
                                      : tr('Скрытые пары ({0})', [hiddenLessons.length])),
                                ),
                              ),
                            );
                      final hiddenCards = [
                        ?hiddenToggle,
                        if (_showHidden)
                          for (final lesson in hiddenLessons)
                            PairCard(
                              lesson: lesson,
                              date: monday.plusDays(index),
                              onRestore: () => sched.unhideLesson(lesson),
                            ),
                      ];

                      return RefreshIndicator(
                        onRefresh: () => sched.refresh(),
                        child: dayLessons.isEmpty
                            ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(0, 72, 0, 80),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 32),
                                    child: Column(
                                      children: [
                                        Icon(Icons.event_available_rounded, size: 48, color: scheme.onSurfaceVariant.withValues(alpha: 0.4)),
                                        const SizedBox(height: 12),
                                        Text(
                                          tr('Пар нет'),
                                          textAlign: TextAlign.center,
                                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: scheme.onSurface),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          sched.effectiveSubgroup != null
                                              ? tr('Проверьте фильтр недели или подгруппы, либо добавьте своё занятие кнопкой +')
                                              : tr('Проверьте фильтр недели или добавьте своё занятие кнопкой +'),
                                          textAlign: TextAlign.center,
                                          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (hiddenCards.isNotEmpty) const SizedBox(height: 16),
                                  ...hiddenCards,
                                ],
                              )
                            : ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(0, 4, 0, 88),
                                children: [
                                  for (final lesson in dayLessons)
                                    PairCard(
                                      lesson: lesson,
                                      date: monday.plusDays(index),
                                      onDelete: lesson.isCustom ? () => _confirmDeleteLesson(context, lesson) : null,
                                      onHide: lesson.isCustom ? null : () => _hideLesson(sched, lesson),
                                      onEdit: () => _editLesson(sched, lesson),
                                      onReset: lesson.isEdited ? () => _resetLesson(sched, lesson) : null,
                                    ),
                                  ...hiddenCards,
                                ],
                              ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SubgroupBar extends StatelessWidget {
  final int subgroupCount;
  final int? selectedSubgroup;
  final ValueChanged<int?> onChanged;

  const _SubgroupBar({required this.subgroupCount, required this.selectedSubgroup, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget chip(String label, int? value) {
      final isSelected = selectedSubgroup == value;
      return ChoiceChip(
        label: Text(label),
        selected: isSelected,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        selectedColor: scheme.primaryContainer,
        backgroundColor: scheme.surfaceContainerLow,
        side: BorderSide(
          color: isSelected ? scheme.primary.withValues(alpha: 0.4) : scheme.outlineVariant.withValues(alpha: 0.6),
        ),
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isSelected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        ),
        onSelected: (_) => onChanged(value),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(
          children: [
            chip(tr('Все'), null),
            for (var i = 1; i <= subgroupCount; i++) ...[const SizedBox(width: 8), chip(tr('Подгруппа {0}', [i]), i)],
          ],
        ),
      ),
    );
  }
}
