import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/current_week.dart';
import '../models/schedule_lesson.dart';
import '../models/sync_status.dart';
import '../services/bmstu_api_service.dart';
import '../services/bmstu_groups_catalog.dart';
import '../services/widget_sync_service.dart';
import '../services/cache_store.dart';
import '../constants/moscow_time.dart';
import '../l10n/l10n.dart';

class ScheduleProvider with ChangeNotifier {
  static const _cachePrefix = 'cached_sched_v1_';
  static const _cacheTimePrefix = 'cached_sched_time_v1_';
  static const _cachedCurrentWeekKey = 'bmstu_cached_current_week_v1';
  static const _cachedCurrentWeekTimeKey = 'bmstu_cached_current_week_time_v1';
  static const subgroupPrefsKey = 'bmstu_selected_subgroups_v1';
  final BmstuApiService apiService;

  /// False for a group the student only looks at in the schedule tab: its schedule
  /// must not end up in the widget or the Live Update.
  final bool isPrimary;

  static const _customLessonsKey = 'bmstu_custom_lessons_v1';

  /// Pairs the student hid, per group: {groupUuid: [ScheduleLesson.hideKey, ...]}.
  /// A preference like the student's own lessons, so it goes into the device backup.
  static const hiddenLessonsKey = 'bmstu_hidden_lessons_v1';

  /// LKS pairs the student corrected, per group: {groupUuid: {original hideKey: lesson JSON}}.
  static const editedLessonsKey = 'bmstu_edited_lessons_v1';
  CurrentWeek? _currentWeek;
  List<ScheduleLesson> _lessons = [];
  List<ScheduleLesson> _customLessons = [];
  Map<String, Set<String>> _hidden = {};
  Map<String, Map<String, ScheduleLesson>> _edited = {};
  bool _localChangesLoaded = false;
  String _currentGroupUuid = '';
  String _currentGroupTitle = '';
  int? _selectedSubgroup;
  String? _loadedSubgroupForUuid;

  int _selectedDay = 1; // 1 = ПН, 6 = СБ
  String _selectedWeekFilter = 'current'; // 'current', 'numerator', 'denominator', 'all'
  bool _isLoading = false;
  String? _errorMessage;
  SyncStatus? _syncStatus;

  ScheduleProvider({required this.apiService, this.isPrimary = true}) {
    // Set default day based on today's weekday in Moscow (1 = Mon ... 7 = Sun)
    final now = MoscowTime.now();
    if (now.weekday >= 1 && now.weekday <= 6) {
      _selectedDay = now.weekday;
    } else {
      _selectedDay = 1; // Mon if Sunday
    }
    loadCustomLessons();
    loadLocalChanges();
    _restoreCachedWeek();
  }

  CurrentWeek? get currentWeek => _currentWeek;
  int get subgroupCount {
    var maxCount = 0;
    for (final l in _lessons) {
      if (l.subgroupCount > maxCount) maxCount = l.subgroupCount;
      for (final s in l.subgroups) {
        if (s > maxCount) maxCount = s;
      }
    }
    return maxCount > 1 ? maxCount : 1;
  }

  bool get hasSubgroups => subgroupCount > 1;
  int? get selectedSubgroup => _selectedSubgroup;
  int? get effectiveSubgroup {
    final selected = _selectedSubgroup;
    if (!hasSubgroups || selected == null || selected < 1 || selected > subgroupCount) {
      return null;
    }
    return selected;
  }

  List<ScheduleLesson> get rawLessons => List.unmodifiable(_lessons);
  /// What the student sees everywhere (schedule, home, widget, Live Update):
  /// the LKS pairs of their subgroup without the hidden ones, plus their own lessons.
  List<ScheduleLesson> get allLessons => [
        ..._groupLessons.where((l) => !_isHidden(l)),
        ..._customLessons,
      ];

  @visibleForTesting
  set lessonsForTest(List<ScheduleLesson> lessons) => _lessons = lessons;

  /// The group's LKS pairs in the student's subgroup, with their edits applied.
  Iterable<ScheduleLesson> get _groupLessons {
    final edits = _edited[_currentGroupUuid] ?? const {};
    return _lessons.where((l) => l.matchesSubgroup(effectiveSubgroup)).map((l) => edits[l.hideKey] ?? l);
  }

  Set<String> get _hiddenKeys => _hidden[_currentGroupUuid] ?? const {};
  bool _isHidden(ScheduleLesson lesson) => !lesson.isCustom && _hiddenKeys.contains(lesson.hideKey);

  /// The pairs of the current group the student hid (in their subgroup).
  List<ScheduleLesson> get hiddenLessons => _groupLessons.where(_isHidden).toList();

  /// Hidden pairs of [day], filtered by weeks like [getLessonsForDay].
  List<ScheduleLesson> hiddenLessonsForDay(int day, String weekFilter) =>
      _filterDay(hiddenLessons, day, weekFilter);

  /// Loads the hidden and edited pairs once; [loadSchedule] waits for it, so the
  /// background widget refresh respects them too.
  ///
  /// Remembers that they are loaded, not a Future of it: a Future runs its listeners in
  /// the zone it was created in (in widget tests, possibly one that no longer runs).
  /// Loading twice at start is harmless.
  Future<void> loadLocalChanges() async {
    if (_localChangesLoaded) return;
    await _loadLocalChanges();
    _localChangesLoaded = true;
  }

  Future<void> _loadLocalChanges() async {
    final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (e) {
      // Like the other loaders: no preferences means nothing hidden or edited
      debugPrint('[ScheduleProvider] Failed to read local changes: $e');
      return;
    }
    var changed = false;
    try {
      final raw = prefs.getString(hiddenLessonsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        _hidden = {
          for (final entry in decoded.entries) entry.key: (entry.value as List).map((k) => k.toString()).toSet(),
        };
        changed = true;
      }
    } catch (e) {
      debugPrint('[ScheduleProvider] Failed to load hidden pairs: $e');
    }
    try {
      final raw = prefs.getString(editedLessonsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        _edited = {
          for (final group in decoded.entries)
            group.key: {
              for (final edit in (group.value as Map<String, dynamic>).entries)
                edit.key: ScheduleLesson.fromJson(edit.value as Map<String, dynamic>),
            },
        };
        changed = true;
      }
    } catch (e) {
      debugPrint('[ScheduleProvider] Failed to load edited pairs: $e');
    }
    if (changed) notifyListeners();
  }

  /// Saves the student's changes to [original], a pair as shown in the schedule.
  /// Their own lesson is replaced; an LKS pair keeps its place in the timetable data
  /// and is shown with [edited]'s fields instead until [resetLesson].
  Future<void> editLesson(ScheduleLesson original, ScheduleLesson edited) async {
    if (original.isCustom) {
      final index = _customLessons.indexWhere((l) => l.id == original.id);
      if (index < 0) return;
      _customLessons[index] = ScheduleLesson.fromJson({...edited.toJson(), 'id': original.id, 'isCustom': true});
      await _saveCustomLessons();
    } else {
      await loadLocalChanges();
      final key = original.hideKey;
      (_edited[_currentGroupUuid] ??= {})[key] = ScheduleLesson.fromJson({
        ...edited.toJson(),
        'id': null,
        'isCustom': false,
        // What the form doesn't edit stays as LKS has it
        'subgroups': original.subgroups,
        'subgroupCount': original.subgroupCount,
        'streamName': original.streamName,
        'isStream': original.isStream,
        'editedFrom': key,
      });
      await _saveEdited();
    }
    notifyListeners();
    _syncWidget();
  }

  /// Shows an edited LKS pair as LKS has it again.
  Future<void> resetLesson(ScheduleLesson lesson) async {
    final key = lesson.editedFrom;
    if (key == null) return;
    await loadLocalChanges();
    final edits = _edited[_currentGroupUuid];
    if (edits == null || edits.remove(key) == null) return;
    if (edits.isEmpty) _edited.remove(_currentGroupUuid);
    notifyListeners();
    _syncWidget();
    await _saveEdited();
  }

  Future<void> _saveEdited() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_edited.isEmpty) {
        await prefs.remove(editedLessonsKey);
      } else {
        await prefs.setString(editedLessonsKey, jsonEncode({
          for (final group in _edited.entries)
            group.key: {for (final edit in group.value.entries) edit.key: edit.value.toJson()},
        }));
      }
    } catch (e) {
      debugPrint('[ScheduleProvider] Failed to save edited pairs: $e');
    }
  }

  Future<void> hideLesson(ScheduleLesson lesson) async {
    if (lesson.isCustom) return;
    await loadLocalChanges();
    (_hidden[_currentGroupUuid] ??= {}).add(lesson.hideKey);
    notifyListeners();
    _syncWidget();
    await _saveHidden();
  }

  Future<void> unhideLesson(ScheduleLesson lesson) async {
    await loadLocalChanges();
    final keys = _hidden[_currentGroupUuid];
    if (keys == null || !keys.remove(lesson.hideKey)) return;
    if (keys.isEmpty) _hidden.remove(_currentGroupUuid);
    notifyListeners();
    _syncWidget();
    await _saveHidden();
  }

  /// Shows every hidden pair of the current group again.
  Future<void> unhideAll() async {
    await loadLocalChanges();
    if (_hidden.remove(_currentGroupUuid) == null) return;
    notifyListeners();
    _syncWidget();
    await _saveHidden();
  }

  Future<void> _saveHidden() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_hidden.isEmpty) {
        await prefs.remove(hiddenLessonsKey);
      } else {
        await prefs.setString(hiddenLessonsKey, jsonEncode({
          for (final entry in _hidden.entries) entry.key: entry.value.toList(),
        }));
      }
    } catch (e) {
      debugPrint('[ScheduleProvider] Failed to save hidden pairs: $e');
    }
  }
  List<ScheduleLesson> get customLessons => _customLessons;
  String get currentGroupUuid => _currentGroupUuid;
  String get currentGroupTitle => _currentGroupTitle;
  int get selectedDay => _selectedDay;
  String get selectedWeekFilter => _selectedWeekFilter;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  SyncStatus? get syncStatus => _syncStatus;

  void setSelectedDay(int day) {
    if (day >= 1 && day <= 6) {
      _selectedDay = day;
      notifyListeners();
    }
  }

  void setSelectedWeekFilter(String filter) {
    _selectedWeekFilter = filter;
    notifyListeners();
  }

  static Future<int?> loadSavedSubgroup(String groupUuid) async {
    if (groupUuid.isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(subgroupPrefsKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final value = decoded[groupUuid];
      final parsed = value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
      return (parsed != null && parsed > 0) ? parsed : null;
    } catch (e) {
      debugPrint('[ScheduleProvider] Failed to load saved subgroup: $e');
      return null;
    }
  }

  static Future<void> saveSubgroupForGroup(String groupUuid, int? subgroup) async {
    if (groupUuid.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final map = <String, int>{};
      final raw = prefs.getString(subgroupPrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final key = entry.key.toString();
            final val = entry.value is num
                ? (entry.value as num).toInt()
                : int.tryParse(entry.value?.toString() ?? '');
            if (val != null && val > 0) map[key] = val;
          }
        }
      }
      if (subgroup == null || subgroup <= 0) {
        map.remove(groupUuid);
      } else {
        map[groupUuid] = subgroup;
      }
      if (map.isEmpty) {
        await prefs.remove(subgroupPrefsKey);
      } else {
        await prefs.setString(subgroupPrefsKey, jsonEncode(map));
      }
    } catch (e) {
      debugPrint('[ScheduleProvider] Failed to save subgroup: $e');
    }
  }

  Future<void> setSelectedSubgroup(int? subgroup) async {
    final normalized = (subgroup != null && subgroup > 0) ? subgroup : null;
    if (_selectedSubgroup == normalized) return;
    _selectedSubgroup = normalized;
    _loadedSubgroupForUuid = _currentGroupUuid;
    notifyListeners();
    _syncWidget();
    if (isPrimary && _currentGroupUuid.isNotEmpty) {
      await saveSubgroupForGroup(_currentGroupUuid, normalized);
    }
  }

  Future<void> _saveScheduleToCache(String groupUuid, List<ScheduleLesson> lessons) async {
    try {
      final jsonList = lessons.map((l) => l.toJson()).toList();
      await CacheStore.instance.write('$_cachePrefix$groupUuid', jsonEncode(jsonList));
      await CacheStore.instance.write('$_cacheTimePrefix$groupUuid', DateTime.now().toIso8601String());
    } catch (e) {
      debugPrint('[ScheduleProvider] Failed to cache schedule: $e');
    }
  }

  Future<List<ScheduleLesson>?> _loadScheduleFromCache(String groupUuid) async {
    try {
      final raw = await CacheStore.instance.read('$_cachePrefix$groupUuid');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded.map((e) => ScheduleLesson.fromJson(e as Map<String, dynamic>)).toList();
    } catch (e) {
      debugPrint('[ScheduleProvider] Corrupted schedule cache ignored: $e');
      return null;
    }
  }

  Future<DateTime?> _loadCacheTimestamp(String groupUuid) async {
    try {
      final raw = await CacheStore.instance.read('$_cacheTimePrefix$groupUuid');
      if (raw != null) return DateTime.tryParse(raw);
    } catch (e) {
      debugPrint('[ScheduleProvider] Failed to read schedule cache time: $e');
    }
    return null;
  }

  void _syncWidget() {
    if (isPrimary) WidgetSyncService.updateScheduleWidget(scheduleProvider: this);
  }

  Future<void> loadCustomLessons() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_customLessonsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List;
        _customLessons = decoded
            .map((e) => ScheduleLesson.fromJson(e as Map<String, dynamic>))
            .toList();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[ScheduleProvider] Failed to load custom lessons: $e');
    }
  }

  Future<void> addCustomLesson(ScheduleLesson lesson) async {
    _customLessons.add(lesson);
    await _saveCustomLessons();
    notifyListeners();
    _syncWidget();
  }

  Future<void> deleteCustomLesson(String id) async {
    _customLessons.removeWhere((l) => l.id == id);
    await _saveCustomLessons();
    notifyListeners();
    _syncWidget();
  }

  Future<void> _saveCustomLessons() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final listJson = _customLessons.map((l) => l.toJson()).toList();
      await prefs.setString(_customLessonsKey, jsonEncode(listJson));
    } catch (e) {
      debugPrint('[ScheduleProvider] Failed to save custom lessons: $e');
    }
  }

  Future<void> _saveCachedCurrentWeek(CurrentWeek week) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cachedCurrentWeekKey, jsonEncode(week.toJson()));
      await prefs.setString(_cachedCurrentWeekTimeKey, DateTime.now().toIso8601String());
    } catch (e) {
      debugPrint('[ScheduleProvider] Failed to cache current week: $e');
    }
  }

  Future<void> _restoreCachedWeek() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cachedCurrentWeekKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final cachedWeek = CurrentWeek.fromJson(decoded);
        final rawTime = prefs.getString(_cachedCurrentWeekTimeKey);
        final cachedAt = rawTime != null ? DateTime.tryParse(rawTime) : null;

        if (cachedAt != null) {
          final now = MoscowTime.now();
          final cachedMsk = MoscowTime.of(cachedAt);
          final weeksPassed = cachedMsk.mondayOfWeek.calendarDaysUntil(now.mondayOfWeek) ~/ 7;

          if (weeksPassed != 0) {
            final newWeekNumber = cachedWeek.weekNumber + weeksPassed;
            final isNum = (weeksPassed % 2 == 0)
                ? cachedWeek.isNumerator
                : !cachedWeek.isNumerator;

            _currentWeek = CurrentWeek(
              weekNumber: newWeekNumber > 0 ? newWeekNumber : 1,
              weekName: isNum ? 'числитель' : 'знаменатель',
              weekShortName: isNum ? 'чс' : 'зн',
              term: cachedWeek.term,
              semesterStarts: cachedWeek.semesterStarts,
              semesterEnds: cachedWeek.semesterEnds,
            );
          } else {
            _currentWeek = cachedWeek;
          }
        } else {
          _currentWeek = cachedWeek;
        }
        notifyListeners();
        return;
      }
    } catch (e) {
      debugPrint('[ScheduleProvider] Error restoring cached week: $e');
    }

    if (_currentWeek == null) {
      _currentWeek = CurrentWeek.defaultWeek();
      notifyListeners();
    }
  }

  // Load schedule for group with offline cache support
  Future<void> loadSchedule({required String groupUuid, required String groupTitle}) async {
    final groupChanged = _currentGroupUuid != groupUuid;
    _currentGroupUuid = groupUuid;
    _currentGroupTitle = groupTitle;
    _errorMessage = null;

    if (groupChanged) {
      _lessons = [];
      _selectedSubgroup = null;
      _loadedSubgroupForUuid = null;
    }

    await loadLocalChanges();

    if (isPrimary && groupUuid.isNotEmpty && _loadedSubgroupForUuid != groupUuid) {
      _selectedSubgroup = await loadSavedSubgroup(groupUuid);
      _loadedSubgroupForUuid = groupUuid;
    }

    // Fast offline preview if lessons or current week are not loaded yet
    if (_currentWeek == null) {
      await _restoreCachedWeek();
    }
    if (_lessons.isEmpty) {
      final cached = await _loadScheduleFromCache(groupUuid);
      if (cached != null && cached.isNotEmpty) {
        _lessons = cached;
        final cachedTime = await _loadCacheTimestamp(groupUuid);
        _syncStatus = SyncStatus(
          lastUpdated: cachedTime ?? DateTime.now(),
          isLive: false,
          itemCount: _lessons.length,
          message: tr('Офлайн-режим (сохранённая копия)'),
        );
        notifyListeners();
      }
    }

    _isLoading = true;
    notifyListeners();

    try {
      // 1. Fetch current week
      final freshWeek = await apiService.getCurrentWeek(fallbackToDefault: false);
      if (freshWeek != null) {
        _currentWeek = freshWeek;
        await _saveCachedCurrentWeek(freshWeek);
      } else if (_currentWeek == null) {
        await _restoreCachedWeek();
      }

      // 2. Fetch fresh lessons from network
      final freshLessons = await apiService.getGroupSchedule(groupUuid);
      if (freshLessons.isNotEmpty) {
        _lessons = freshLessons;
        await _saveScheduleToCache(groupUuid, freshLessons);
        _syncStatus = SyncStatus(
          lastUpdated: DateTime.now(),
          isLive: true,
          itemCount: _lessons.length,
        );
      } else {
        // Empty lessons returned (or public endpoint gave empty)
        if (_lessons.isEmpty) {
          final cached = await _loadScheduleFromCache(groupUuid);
          if (cached != null && cached.isNotEmpty) {
            _lessons = cached;
          }
        }
        final cachedTime = await _loadCacheTimestamp(groupUuid);
        _syncStatus = SyncStatus(
          lastUpdated: cachedTime ?? DateTime.now(),
          isLive: false,
          itemCount: _lessons.length,
          message: _lessons.isNotEmpty
              ? tr('Офлайн-режим (сохранённая копия)')
              : tr('Расписание не найдено'),
        );
      }

      _isLoading = false;
      notifyListeners();
      _syncWidget();
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');

      if (_currentWeek == null) {
        await _restoreCachedWeek();
      }

      // Offline fallback: restore from cache if not already restored
      if (_lessons.isEmpty) {
        final cached = await _loadScheduleFromCache(groupUuid);
        if (cached != null && cached.isNotEmpty) {
          _lessons = cached;
        }
      }

      final cachedTime = await _loadCacheTimestamp(groupUuid);
      _syncStatus = SyncStatus(
        lastUpdated: cachedTime ?? DateTime.now(),
        isLive: false,
        itemCount: _lessons.length,
        message: _lessons.isNotEmpty
            ? tr('Офлайн-режим (сохранённая копия)')
            : tr('Ошибка обновления: {0}', [_errorMessage]),
      );
      _isLoading = false;
      notifyListeners();
      if (_lessons.isNotEmpty) {
        _syncWidget();
      }
    }
  }

  Future<void> refresh() async {
    if (_currentGroupUuid.isNotEmpty) {
      await loadSchedule(groupUuid: _currentGroupUuid, groupTitle: _currentGroupTitle);
    }
  }

  // Switch group
  Future<void> switchGroup(BmstuGroup group) async {
    await loadSchedule(groupUuid: group.uuid, groupTitle: group.title);
  }

  // Filter lessons for selected day
  List<ScheduleLesson> get lessonsForSelectedDay {
    return getLessonsForDay(_selectedDay, _selectedWeekFilter);
  }

  // Filter lessons for today
  List<ScheduleLesson> get lessonsForToday {
    final now = MoscowTime.now();
    if (now.weekday < 1 || now.weekday > 7) return [];
    return getLessonsForDay(now.weekday, 'current');
  }

  // Tomorrow's date and weekday calculations
  DateTime get tomorrowDate => MoscowTime.now().plusDays(1);
  int get tomorrowWeekday => tomorrowDate.weekday; // 1 = Mon ... 7 = Sun

  bool get isTomorrowNumerator {
    final curNum = _currentWeek?.isNumerator ?? true;
    // If tomorrow is Monday, week changes parity
    return tomorrowWeekday == 1 ? !curNum : curNum;
  }

  String get tomorrowDayTitle => getWeekdayFullName(tomorrowWeekday);

  static int _compareLessons(ScheduleLesson a, ScheduleLesson b) {
    final timeCmp = a.startTime.compareTo(b.startTime);
    if (timeCmp != 0) return timeCmp;
    final slotCmp = a.time.compareTo(b.time);
    if (slotCmp != 0) return slotCmp;
    final subA = a.subgroups.isEmpty ? 0 : a.subgroups.first;
    final subB = b.subgroups.isEmpty ? 0 : b.subgroups.first;
    return subA.compareTo(subB);
  }

  // Filter lessons for tomorrow
  List<ScheduleLesson> get lessonsForTomorrow {
    if (tomorrowWeekday < 1 || tomorrowWeekday > 7) return [];
    final dayLessons = allLessons.where((l) => l.day == tomorrowWeekday).toList();
    final isNum = isTomorrowNumerator;
    final filtered = dayLessons.where((l) => l.matchesWeek(isNumeratorWeek: isNum)).toList();
    filtered.sort(_compareLessons);
    return filtered;
  }

  List<ScheduleLesson> getLessonsForDay(int day, String weekFilter) => _filterDay(allLessons, day, weekFilter);

  List<ScheduleLesson> _filterDay(List<ScheduleLesson> lessons, int day, String weekFilter) {
    final dayLessons = lessons.where((l) => l.day == day).toList();

    List<ScheduleLesson> filtered;
    if (weekFilter == 'all') {
      filtered = dayLessons;
    } else if (weekFilter == 'numerator') {
      filtered = dayLessons.where((l) => l.isEveryWeek || l.isNumerator).toList();
    } else if (weekFilter == 'denominator') {
      filtered = dayLessons.where((l) => l.isEveryWeek || l.isDenominator).toList();
    } else {
      // 'current'
      final isNum = _currentWeek?.isNumerator ?? true;
      filtered = dayLessons.where((l) => l.matchesWeek(isNumeratorWeek: isNum)).toList();
    }

    filtered.sort(_compareLessons);
    return filtered;
  }

  bool isDateNumerator(DateTime date) {
    final currentNum = _currentWeek?.isNumerator ?? true;
    final now = MoscowTime.now();
    final weekDiff = now.mondayOfWeek.calendarDaysUntil(date.mondayOfWeek) ~/ 7;
    return weekDiff % 2 == 0 ? currentNum : !currentNum;
  }

  String formatCountdownDuration(Duration diff) {
    if (diff.isNegative) return tr('0 с');
    final days = diff.inDays;
    final hours = diff.inHours % 24;
    final minutes = diff.inMinutes % 60;
    final seconds = diff.inSeconds % 60;

    final parts = <String>[];
    if (days > 0) parts.add(tr('{0} д', [days]));
    if (hours > 0 || days > 0) parts.add(tr('{0} ч', [hours]));
    if (minutes > 0 || hours > 0 || days > 0) parts.add(tr('{0} мин', [minutes]));
    parts.add(tr('{0} с', [seconds]));

    return parts.join(' ');
  }

  static List<String> get _weekdayNames => [
    '',
    tr('Понедельник'),
    tr('Вторник'),
    tr('Среда'),
    tr('Четверг'),
    tr('Пятница'),
    tr('Суббота'),
    tr('Воскресенье'),
  ];

  static String getWeekdayFullName(int weekday) {
    if (weekday >= 1 && weekday <= 7) return _weekdayNames[weekday];
    return '';
  }

  // Live pair analysis with real-time countdown (days, hours, minutes, seconds)
  LivePairStatus getLivePairStatus() {
    final now = MoscowTime.now();
    final todayLessons = lessonsForToday;

    // 1. Check if a pair is currently active
    for (final lesson in todayLessons) {
      final startParts = lesson.startTime.split(':');
      final endParts = lesson.endTime.split(':');
      if (startParts.length == 2 && endParts.length == 2) {
        final startDt = DateTime(
          now.year,
          now.month,
          now.day,
          int.tryParse(startParts[0]) ?? 0,
          int.tryParse(startParts[1]) ?? 0,
          0,
        );
        final endDt = DateTime(
          now.year,
          now.month,
          now.day,
          int.tryParse(endParts[0]) ?? 0,
          int.tryParse(endParts[1]) ?? 0,
          0,
        );

        if (now.isAfter(startDt) && now.isBefore(endDt)) {
          final diff = endDt.difference(now);
          final formatted = formatCountdownDuration(diff);
          return LivePairStatus(
            type: LivePairType.inProgress,
            currentLesson: lesson,
            timeRemaining: diff,
            timeRemainingFormatted: formatted,
            targetDateTime: endDt,
            headline: tr('Идёт пара • ещё {0}', [formatted]),
            subline: tr('{0} ({1}) • до {2}', [lesson.disciplineTitle, lesson.displayAudiences, lesson.endTime]),
          );
        }
      }
    }

    // 2. Check for next upcoming pair today
    for (final lesson in todayLessons) {
      final startParts = lesson.startTime.split(':');
      if (startParts.length == 2) {
        final startDt = DateTime(
          now.year,
          now.month,
          now.day,
          int.tryParse(startParts[0]) ?? 0,
          int.tryParse(startParts[1]) ?? 0,
          0,
        );
        if (now.isBefore(startDt)) {
          final diff = startDt.difference(now);
          final formatted = formatCountdownDuration(diff);
          return LivePairStatus(
            type: LivePairType.upcoming,
            nextLesson: lesson,
            timeRemaining: diff,
            timeRemainingFormatted: formatted,
            targetDateTime: startDt,
            headline: tr('Следующая пара через {0}', [formatted]),
            subline: '${lesson.disciplineTitle} • ${lesson.startTime} (${lesson.displayAudiences})',
          );
        }
      }
    }

    // 3. If today's pairs are over or today has no pairs, look forward for the next pair
    for (int offset = 1; offset <= 14; offset++) {
      final checkDate = now.plusDays(offset);
      final checkWeekday = checkDate.weekday;
      if (checkWeekday >= 1 && checkWeekday <= 7) {
        final isCheckNumerator = isDateNumerator(checkDate);
        final dayLessons = allLessons
            .where((l) => l.day == checkWeekday && l.matchesWeek(isNumeratorWeek: isCheckNumerator))
            .toList();
        dayLessons.sort(_compareLessons);

        if (dayLessons.isNotEmpty) {
          final nextLesson = dayLessons.first;
          final startParts = nextLesson.startTime.split(':');
          if (startParts.length == 2) {
            final targetDt = DateTime(
              checkDate.year,
              checkDate.month,
              checkDate.day,
              int.tryParse(startParts[0]) ?? 0,
              int.tryParse(startParts[1]) ?? 0,
              0,
            );
            final diff = MoscowTime.instantOf(targetDt).difference(MoscowTime.instantOf(now));
            final formatted = formatCountdownDuration(diff);

            final String dayLabel;
            if (offset == 1) {
              dayLabel = tr('Завтра в ');
            } else {
              dayLabel = tr('{0} в ', [getWeekdayFullName(checkWeekday)]);
            }

            return LivePairStatus(
              type: offset == 1 && todayLessons.isNotEmpty
                  ? LivePairType.finishedForToday
                  : LivePairType.upcoming,
              nextLesson: nextLesson,
              timeRemaining: diff,
              timeRemainingFormatted: formatted,
              targetDateTime: targetDt,
              headline: tr('Следующая пара через {0}', [formatted]),
              subline: '${nextLesson.disciplineTitle} • $dayLabel${nextLesson.startTime} (${nextLesson.displayAudiences})',
            );
          }
        }
      }
    }

    // 4. Default fallback when no lessons exist in schedule
    if (now.weekday == 7) {
      return LivePairStatus(
        type: LivePairType.sunday,
        headline: tr('Воскресенье — выходной!'),
        subline: tr('Заряжайте батарейки, готовьтесь к новой неделе!'),
      );
    }

    return LivePairStatus(
      type: LivePairType.noPairsToday,
      headline: tr('Расписание свободно'),
      subline: tr('Отличный день, чтобы ботать в библиотеке или отдыхать!'),
    );
  }
}

enum LivePairType {
  inProgress,
  upcoming,
  noPairsToday,
  finishedForToday,
  sunday,
}

class LivePairStatus {
  final LivePairType type;
  final ScheduleLesson? currentLesson;
  final ScheduleLesson? nextLesson;
  final Duration? timeRemaining;
  final String timeRemainingFormatted;
  final DateTime? targetDateTime;
  final String headline;
  final String subline;

  LivePairStatus({
    required this.type,
    this.currentLesson,
    this.nextLesson,
    this.timeRemaining,
    this.timeRemainingFormatted = '',
    this.targetDateTime,
    required this.headline,
    required this.subline,
  });

  int get minutesRemaining => timeRemaining?.inMinutes ?? 0;
}
