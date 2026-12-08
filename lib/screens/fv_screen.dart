import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/fv_provider.dart';
import '../models/physical_culture.dart';
import '../widgets/offline_status_banner.dart';
import '../providers/schedule_provider.dart';
import '../l10n/l10n.dart';

class FvScreen extends StatelessWidget {
  const FvScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final auth = context.watch<AuthProvider>();
    final fv = context.watch<FvProvider>();
    final sched = context.watch<ScheduleProvider>();
    final data = fv.data;
    final currentWeekNum = sched.currentWeek?.weekNumber ?? 1;
    final passport = data?.healthPassportInfo() ?? const HealthPassportInfo.unknown();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr('Физкультура и спорт'),
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: tr('Обновить данные ФКиС'),
            onPressed: fv.isLoading ? null : () => fv.refresh(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => fv.refresh(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Offline Banner
              if (!auth.isGuest && fv.syncStatus != null && !fv.syncStatus!.isLive) ...[
                OfflineStatusBanner(
                  message: fv.syncStatus?.message,
                  lastUpdated: fv.syncStatus?.lastUpdated,
                  onRetry: fv.isLoading ? null : () => fv.refresh(),
                ),
                const SizedBox(height: 8),
              ],

              // Guest Mode Notice
              if (auth.isGuest) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, color: colorScheme.onSecondaryContainer),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          tr('В гостевом режиме отображаются базовые нормативы. Авторизуйтесь, чтобы видеть свои баллы и записи.'),
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.onSecondaryContainer,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Loading indicator
              if (fv.isLoading) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ] else ...[
                if (!auth.isGuest && passport.needsAttention) ...[
                  _buildHealthPassportWarningBanner(context, passport),
                  const SizedBox(height: 16),
                ],
                // 1. Progress Cards (Bally & Poseshcheniya)
                Row(
                  children: [
                    // Points Card (60 target)
                    Expanded(
                      child: _buildMetricCard(
                        context,
                        title: tr('Баллы БРС'),
                        current: data?.studyPoints ?? 0,
                        target: PhysicalCultureData.targetPoints,
                        progress: data?.pointsProgress ?? 0.0,
                        unit: tr('б.'),
                        icon: Icons.sports_score_rounded,
                        accentColor: colorScheme.primary,
                        containerColor: colorScheme.primaryContainer,
                        onContainerColor: colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Visits Card (25 target)
                    Expanded(
                      child: _buildMetricCard(
                        context,
                        title: tr('Посещения'),
                        current: data?.studyAttends ?? 0,
                        target: PhysicalCultureData.targetAttends,
                        progress: data?.attendsProgress ?? 0.0,
                        unit: tr('пос.'),
                        icon: Icons.directions_run_rounded,
                        accentColor: colorScheme.tertiary,
                        containerColor: colorScheme.tertiaryContainer,
                        onContainerColor: colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Overall Credit Status Banner with 2-visits/week completion forecast
                _buildCreditStatusBanner(context, data, currentWeekNum),
                const SizedBox(height: 24),

                // 2. Active Teacher Signups / Current Records
                Row(
                  children: [
                    Icon(Icons.assignment_turned_in_rounded, size: 20, color: colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr('Текущие записи к преподавателям'),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (data == null || data.groups.isEmpty)
                  _buildEmptyRecordsCard(context)
                else
                  ...data.groups.map((record) => _buildRecordCard(context, record)),

                const SizedBox(height: 24),

                // 3. Medical Group Card
                Row(
                  children: [
                    Icon(Icons.medical_services_rounded, size: 20, color: colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr('Паспорт здоровья'),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildMedicalCard(context, data),

                // 4. Semester History (if available)
                if (data != null && data.studyResults.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Icon(Icons.history_rounded, size: 20, color: colorScheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr('История по семестрам'),
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _buildHistoryCard(context, data.studyResults),
                ],

                const SizedBox(height: 32),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCard(
    BuildContext context, {
    required String title,
    required int current,
    required int target,
    required double progress,
    required String unit,
    required IconData icon,
    required Color accentColor,
    required Color containerColor,
    required Color onContainerColor,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final percent = (progress * 100).toInt();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surfaceContainer : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant,
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: containerColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: onContainerColor, size: 20),
              ),
              const Spacer(),
              Text(
                '$percent%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: accentColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: '$current ',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: colorScheme.onSurface,
                  ),
                ),
                TextSpan(
                  text: '/ $target $unit',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(accentColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCreditStatusBanner(BuildContext context, PhysicalCultureData? data, int currentWeekNum) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCompleted = data?.isCreditReady ?? false;
    final pointsLeft = ((data?.studyPoints ?? 0) < PhysicalCultureData.targetPoints)
        ? (PhysicalCultureData.targetPoints - (data?.studyPoints ?? 0))
        : 0;
    final attendsLeft = ((data?.studyAttends ?? 0) < PhysicalCultureData.targetAttends)
        ? (PhysicalCultureData.targetAttends - (data?.studyAttends ?? 0))
        : 0;

    // В МГТУ им. Баумана на физкультуру разрешено ходить максимум 2 раза в неделю
    final weeksNeeded = (attendsLeft / 2).ceil();
    final remainingWeeks = (17 - currentWeekNum).clamp(0, 17);
    final isRisk = !isCompleted && (weeksNeeded > remainingWeeks);

    final bannerBg = isCompleted
        ? colorScheme.primaryContainer.withValues(alpha: 0.6)
        : (isRisk
            ? Colors.red.withValues(alpha: 0.12)
            : colorScheme.secondaryContainer.withValues(alpha: 0.6));
    final bannerBorder = isCompleted
        ? colorScheme.primary.withValues(alpha: 0.35)
        : (isRisk ? Colors.red.withValues(alpha: 0.4) : colorScheme.secondary.withValues(alpha: 0.35));
    final iconColor = isCompleted
        ? colorScheme.primary
        : (isRisk ? Colors.red : colorScheme.secondary);
    final textColor = isCompleted
        ? colorScheme.onPrimaryContainer
        : (isRisk ? theme.colorScheme.onSurface : colorScheme.onSecondaryContainer);

    String weeksWord(int n) => plural(n, 'неделю', 'недели', 'недель', en: 'week', enMany: 'weeks');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: bannerBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: bannerBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isCompleted
                    ? Icons.check_circle_rounded
                    : (isRisk ? Icons.warning_amber_rounded : Icons.timer_outlined),
                color: iconColor,
                size: 26,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isCompleted
                      ? tr('Зачёт по физкультуре закрыт!')
                      : (weeksNeeded <= 0
                          ? tr('Все посещения закрыты!')
                          : tr('Зачёт закроется через {0} {1}', [weeksNeeded, weeksWord(weeksNeeded)])),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
          if (!isCompleted) ...[
            const SizedBox(height: 8),
            Text(
              tr('Расчёт при лимите 2 посещения в неделю. До норматива осталось: {0}{1}{2}.', [attendsLeft > 0 ? tr('{0} пос.', [attendsLeft]) : "", attendsLeft > 0 && pointsLeft > 0 ? tr(' и ') : "", pointsLeft > 0 ? tr('{0} б.', [pointsLeft]) : ""]),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: textColor.withValues(alpha: 0.85),
                height: 1.3,
              ),
            ),
            if (isRisk) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline_rounded, color: Colors.red, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tr('Внимание: до конца семестра осталось {0} {1}. Чтобы успеть до зачётной недели, сдайте контрольные нормативы или запишитесь на отработки.', [remainingWeeks, weeksWord(remainingWeeks)]),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.red,
                        height: 1.25,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ] else ...[
            const SizedBox(height: 4),
            Text(
              tr('Все требования выполнены: 60/60 баллов и не менее 25 посещений.'),
              style: TextStyle(
                fontSize: 12,
                color: textColor.withValues(alpha: 0.8),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecordCard(BuildContext context, FvRecord record) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surfaceContainer : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant,
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Day, Time, Section
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.event_rounded, size: 14, color: colorScheme.onPrimaryContainer),
                    const SizedBox(width: 6),
                    Text(
                      '${record.weekDay} • ${record.time}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: colorScheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  record.section,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onTertiaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Teacher Name
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 16,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Преподаватель'),
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      record.teacherName,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Place
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.location_on_outlined,
                  size: 16,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Место проведения занятий'),
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      record.place,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyRecordsCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surfaceContainer : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant,
        ),
      ),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.event_busy_rounded,
              size: 44,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 10),
            Text(
              tr('Нет активных записей'),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr('Запись на занятия по ФКиС открывается по расписанию кафедры ФВ в ЛКС'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHealthPassportWarningBanner(BuildContext context, HealthPassportInfo passport) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isExpired = passport.isExpired;

    final bg = isExpired
        ? colorScheme.errorContainer.withValues(alpha: 0.75)
        : (isDark ? const Color(0xFFF59E0B).withValues(alpha: 0.16) : const Color(0xFFFEF3C7));
    final border = isExpired
        ? colorScheme.error.withValues(alpha: 0.5)
        : const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.45 : 0.5);
    final iconColor = isExpired
        ? colorScheme.error
        : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));
    final titleColor = isExpired
        ? colorScheme.onErrorContainer
        : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));
    final bodyColor = isExpired
        ? colorScheme.onErrorContainer
        : (isDark ? colorScheme.onSurface : const Color(0xFF78350F));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isExpired ? Icons.gpp_bad_rounded : Icons.warning_amber_rounded,
                color: iconColor,
                size: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  passport.warningTitle ?? '',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: titleColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            passport.warningDescription ?? '',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: bodyColor,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMedicalCard(BuildContext context, PhysicalCultureData? data) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final passport = data?.healthPassportInfo() ?? const HealthPassportInfo.unknown();

    final borderColor = passport.isExpired
        ? colorScheme.error.withValues(alpha: 0.5)
        : (passport.isExpiringSoon
            ? const Color(0xFFF59E0B).withValues(alpha: 0.5)
            : colorScheme.outlineVariant);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surfaceContainer : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Группа здоровья'),
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      data?.medGroup ?? tr('Основная с плаванием'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              if (data?.medSwim == true) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.pool_rounded, size: 14, color: colorScheme.onSecondaryContainer),
                      const SizedBox(width: 4),
                      Text(
                        tr('Бассейн'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (data?.medDate != null && data!.medDate!.isNotEmpty) ...[
            Divider(height: 20, color: colorScheme.outlineVariant),
            Row(
              children: [
                Icon(
                  Icons.calendar_today_rounded,
                  size: 14,
                  color: passport.isExpired
                      ? colorScheme.error
                      : (passport.isExpiringSoon
                          ? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309))
                          : colorScheme.onSurfaceVariant),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    passport.expiryDate != null
                        ? tr(passport.isExpired ? 'Действовал до: {0}' : 'Действует до: {0}', [passport.formattedFullDate])
                        : tr('Справка действует до: {0}', [data.medDate]),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: passport.needsAttention ? FontWeight.w600 : FontWeight.w500,
                      color: passport.isExpired
                          ? colorScheme.error
                          : (passport.isExpiringSoon
                              ? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309))
                              : colorScheme.onSurfaceVariant),
                    ),
                  ),
                ),
              ],
            ),
            if (passport.shortBadge != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: passport.isExpired
                      ? colorScheme.errorContainer
                      : (isDark ? const Color(0xFFF59E0B).withValues(alpha: 0.2) : const Color(0xFFFEF3C7)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  passport.shortBadge!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: passport.isExpired
                        ? colorScheme.onErrorContainer
                        : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309)),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildHistoryCard(BuildContext context, List<FvTermHistory> history) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surfaceContainer : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        children: history.map((item) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  tr('Семестр {0}', [item.term]),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        tr('{0} б.', [item.points]),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: colorScheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        tr('{0} пос.', [item.attend]),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}
