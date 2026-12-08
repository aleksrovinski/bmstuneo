import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/auth_provider.dart';
import '../providers/schedule_provider.dart';
import '../providers/progress_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/language_provider.dart';
import '../services/widget_sync_service.dart';
import '../services/cache_service.dart';
import '../constants/app_mode.dart';
import '../constants/app_version.dart';
import '../services/app_update.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/bmstu_neo_logo.dart';
import '../widgets/group_picker_sheet.dart';
import 'login_screen.dart';
import '../widgets/live_activity_settings_sheet.dart';
import '../widgets/notification_settings_card.dart';
import '../l10n/l10n.dart';

/// Everything configurable, opened from the gear on the profile tab.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  CacheStats? _cacheStats;
  bool _isLoadingCacheStats = false;

  @override
  void initState() {
    super.initState();
    _loadCacheStats();
  }

  Future<void> _loadCacheStats() async {
    setState(() => _isLoadingCacheStats = true);
    final stats = await AppCacheManager.instance.getStats();
    if (mounted) {
      setState(() {
        _cacheStats = stats;
        _isLoadingCacheStats = false;
      });
    }
  }

  Future<void> _clearCache() async {
    await AppCacheManager.instance.clearAll();
    await _loadCacheStats();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Кэш данных очищен'))),
      );
    }
  }

  Future<void> _syncAll() async {
    final auth = context.read<AuthProvider>();
    final sched = context.read<ScheduleProvider>();
    final prog = context.read<ProgressProvider>();
    await Future.wait([
      sched.refresh(),
      if (auth.isFullAuth) auth.refreshProfile(),
      if (auth.isFullAuth && (auth.userProfile?.stageUuid.isNotEmpty ?? false)) prog.refresh(),
    ]);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Данные обновлены из ЛКС'))),
      );
    }
  }

  Future<void> _pickPrimaryGroup() async {
    final auth = context.read<AuthProvider>();
    final group = await GroupPickerSheet.show(context, currentGroupTitle: auth.currentGroupTitle);
    if (group != null) await auth.setPrimaryGroup(group);
  }

  /// The widget and Live Activity draw their texts from the synced schedule: resend it in the new language.
  Future<void> _setLanguage(LanguageProvider lang, AppLanguage language) async {
    final sched = context.read<ScheduleProvider>();
    await lang.setLanguage(language);
    await WidgetSyncService.updateScheduleWidget(scheduleProvider: sched);
  }

  Future<void> _addWidget() async {
    final sched = context.read<ScheduleProvider>();
    await WidgetSyncService.updateScheduleWidget(scheduleProvider: sched);
    if (!mounted) return;

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      _showIosWidgetInstructions(context);
      return;
    }

    final pinned = await WidgetSyncService.isPinningSupported() && await WidgetSyncService.pinWidget();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pinned
            ? tr('Подтвердите добавление виджета на экране')
            : tr('Удерживайте палец на рабочем столе → Виджеты → BMSTU neo')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final sched = context.watch<ScheduleProvider>();
    final prog = context.watch<ProgressProvider>();
    final themeProv = context.watch<ThemeProvider>();
    final timeFormat = DateFormat('dd.MM HH:mm');

    return Scaffold(
      appBar: AppBar(title: Text(tr('Настройки'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _SectionTitle(tr('Основная группа')),
          _Group(children: [
            ListTile(
              leading: const Icon(Icons.groups_rounded),
              title: Text(auth.currentGroupTitle),
              subtitle: Text(auth.hasPrimaryOverride
                  ? tr('Выбрана вручную · своя группа {0}', [auth.ownGroupTitle])
                  : (auth.isGuest ? tr('Главная, виджет и уведомления — по этой группе') : tr('Своя группа из ЛКС'))),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _pickPrimaryGroup,
            ),
            if (sched.hasSubgroups) _buildSubgroupTile(context, sched),
            if (sched.hiddenLessons.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: Text(tr('Скрытые пары: {0}', [sched.hiddenLessons.length])),
                subtitle: Text(tr('Не видны в расписании, на главной и в виджете')),
                trailing: TextButton(onPressed: () => _unhideAll(sched), child: Text(tr('Вернуть все'))),
              ),
            if (auth.hasPrimaryOverride)
              ListTile(
                leading: const Icon(Icons.undo_rounded),
                title: Text(tr('Вернуть свою группу ({0})', [auth.ownGroupTitle])),
                onTap: () => auth.setPrimaryGroup(null),
              ),
          ]),

          if (auth.isFullAuth) ...[
            _SectionTitle(tr('Вход в ЛКС')),
            _Group(children: [
              SwitchListTile(
                secondary: const Icon(Icons.password_rounded),
                title: Text(tr('Сохранять пароль')),
                subtitle: Text(auth.isPasswordSaved ? LoginScreen.passwordSavedHint : LoginScreen.passwordNotSavedHint),
                value: auth.isPasswordSaved,
                onChanged: _setPasswordSaved,
              ),
            ]),
          ],

          _SectionTitle(tr('Оформление')),
          _Group(children: [
            _buildThemeTile(context, themeProv),
            _buildLanguageTile(context),
            // Only during the season (December – January 14): off-season there is nothing to toggle
            if (themeProv.isFestiveSeason)
              SwitchListTile(
                secondary: const Icon(Icons.ac_unit_rounded),
                title: Text(tr('Новогоднее настроение')),
                subtitle: Text(tr('Снег в приложении, гирлянда и праздничные приветствия')),
                value: themeProv.festiveEnabled,
                onChanged: themeProv.setFestiveEnabled,
              ),
          ]),

          _SectionTitle(tr('Уведомления и виджет')),
          // Hides itself when there is nothing to notify about (guest without mail, demo)
          const NotificationSettingsCard(),
          _Group(children: [
            ListTile(
              leading: const Icon(Icons.timelapse_rounded),
              title: Text(tr('Текущая пара в уведомлении')),
              subtitle: Text(tr('Live Update с таймером')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => LiveActivitySettingsSheet.show(context),
            ),
            ListTile(
              leading: const Icon(Icons.widgets_rounded),
              title: Text(tr('Виджет на рабочий стол')),
              subtitle: Text(tr('Пары на сегодня или на завтра')),
              trailing: const Icon(Icons.add_rounded),
              onTap: _addWidget,
            ),
          ]),

          _SectionTitle(tr('Данные')),
          _Group(children: [
            ListTile(
              leading: const Icon(Icons.calendar_month_rounded),
              title: Text(tr('Расписание группы')),
              subtitle: Text(_syncLine(sched.syncStatus?.isLive, sched.syncStatus?.lastUpdated, timeFormat,
                  tr('{0} занятий', [sched.allLessons.length]))),
            ),
            if (auth.isFullAuth)
              ListTile(
                leading: const Icon(Icons.school_rounded),
                title: Text(tr('Успеваемость')),
                subtitle: Text(_syncLine(prog.syncStatus?.isLive, prog.syncStatus?.lastUpdated, timeFormat,
                    tr('{0} дисциплин', [prog.disciplines.length]))),
              ),
            ListTile(
              leading: const Icon(Icons.sync_rounded),
              title: Text(tr('Обновить всё сейчас')),
              enabled: !(sched.isLoading || prog.isLoading),
              onTap: _syncAll,
            ),
            ListTile(
              leading: const Icon(Icons.cleaning_services_rounded),
              title: Text(tr('Очистить кэш')),
              subtitle: Text(tr('Нужен для работы без интернета')),
              trailing: Text(
                _isLoadingCacheStats ? '…' : (_cacheStats?.formattedTotalSize ?? tr('{0} КБ', [0])),
                style: Theme.of(context).textTheme.labelLarge,
              ),
              onTap: _clearCache,
            ),
          ]),

          _SectionTitle(tr('О приложении')),
          _Group(children: [
            ListTile(
              leading: const BmstuNeoLogo(size: 32),
              title: Text('${AppVersion.appName} ${AppVersion.displayVersion}'),
              subtitle: Text(AppMode.isDemo
                  ? tr('Демо-версия: данные вымышленные, ЛКС не используется')
                  : tr('Неофициальный клиент ЛКС МГТУ им. Н.Э. Баумана')),
            ),
            if (AppUpdater.isSupported)
              ListTile(
                leading: const Icon(Icons.system_update_rounded),
                title: Text(tr('Проверить обновления')),
                onTap: () => AppUpdateDialog.checkNow(context),
              ),
          ]),
        ],
      ),
    );
  }

  Future<void> _setPasswordSaved(bool save) async {
    final auth = context.read<AuthProvider>();
    if (!save) {
      await auth.forgetPassword();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Пароль удалён с устройства'))),
      );
      return;
    }
    // The password isn't kept anywhere to save it from: ask for it once more.
    // The login form has "Сохранить пароль" ticked by default.
    await LoginScreen.showReauth(context);
  }

  Future<void> _unhideAll(ScheduleProvider sched) async {
    final count = sched.hiddenLessons.length;
    await sched.unhideAll();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('Пары снова видны: {0}', [count]))),
    );
  }

  String _syncLine(bool? isLive, DateTime? updated, DateFormat format, String count) {
    if (updated == null) return tr('Ещё не загружено');
    return tr(isLive == true ? 'Обновлено {0} · {1}' : 'Сохранённая копия {0} · {1}', [format.format(updated), count]);
  }

  Widget _buildSubgroupTile(BuildContext context, ScheduleProvider sched) {
    final scheme = Theme.of(context).colorScheme;
    final selectedSubgroup = sched.effectiveSubgroup;

    Widget chip(String label, int? value) {
      final isSelected = selectedSubgroup == value;
      return ChoiceChip(
        label: Text(label),
        selected: isSelected,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        selectedColor: scheme.primaryContainer,
        backgroundColor: scheme.surfaceContainerHighest,
        side: BorderSide(
          color: isSelected
              ? scheme.primary.withValues(alpha: 0.4)
              : scheme.outlineVariant.withValues(alpha: 0.6),
        ),
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isSelected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        ),
        onSelected: (_) => sched.setSelectedSubgroup(value),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.people_outline_rounded, color: scheme.onSurfaceVariant),
              const SizedBox(width: 16),
              Expanded(
                child: Text(tr('Подгруппа'), style: Theme.of(context).textTheme.bodyLarge),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              chip(tr('Все'), null),
              for (var i = 1; i <= sched.subgroupCount; i++) chip(tr('Подгруппа {0}', [i]), i),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageTile(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Язык интерфейса'), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<AppLanguage>(
              segments: [
                for (final l in AppLanguage.values)
                  ButtonSegment(
                    value: l,
                    label: Text(l.title),
                  ),
              ],
              showSelectedIcon: false,
              selected: {lang.language},
              onSelectionChanged: (set) => _setLanguage(lang, set.first),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThemeTile(BuildContext context, ThemeProvider themeProv) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<AppThemeMode>(
              segments: [
                for (final mode in AppThemeMode.values)
                  ButtonSegment(
                    value: mode,
                    icon: Icon(mode.icon, size: 18),
                    label: Text(mode == AppThemeMode.system ? tr('Авто') : mode.title),
                  ),
              ],
              showSelectedIcon: false,
              selected: {themeProv.themeMode},
              onSelectionChanged: (set) => themeProv.setThemeMode(set.first),
            ),
          ),
          const SizedBox(height: 16),
          Text(tr('Цвет: {0}', [themeProv.accentColor.title]), style: theme.textTheme.labelLarge),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in AppAccentColor.values)
                _AccentSwatch(
                  color: item,
                  selected: themeProv.accentColor == item,
                  onTap: () => themeProv.setAccentColor(item),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _showIosWidgetInstructions(BuildContext context) {
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Как добавить виджет'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Text(tr('1. Зажмите свободное место на экране «Домой».')),
              const SizedBox(height: 6),
              Text(tr('2. Нажмите «+» в верхнем углу.')),
              const SizedBox(height: 6),
              Text(tr('3. Найдите BMSTU neo и выберите размер.')),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Понятно'))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Rounded block that holds related rows, separated by thin dividers.
class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 56, color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  final AppAccentColor color;
  final bool selected;
  final VoidCallback onTap;

  const _AccentSwatch({required this.color, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDynamic = color == AppAccentColor.dynamicColor;
    return Tooltip(
      message: color.title,
      child: Semantics(
        button: true,
        selected: selected,
        label: color.title,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: isDynamic
                  ? const SweepGradient(colors: [
                      Color(0xFF388E3C),
                      Color(0xFF1976D2),
                      Color(0xFF7B1FA2),
                      Color(0xFFE64A19),
                      Color(0xFF388E3C),
                    ])
                  : null,
              color: isDynamic ? null : color.color,
              border: Border.all(
                color: selected ? theme.colorScheme.onSurface : Colors.transparent,
                width: 2.5,
              ),
            ),
            child: selected
                ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
                : (isDynamic ? const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 18) : null),
          ),
        ),
      ),
    );
  }
}
