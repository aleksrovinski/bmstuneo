import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/physical_culture.dart';
import '../models/sync_status.dart';
import '../services/bmstu_api_service.dart';
import '../services/cache_store.dart';
import '../l10n/l10n.dart';

class FvProvider with ChangeNotifier {
  static const _cacheFvPrefix = 'cached_fv_v1_';
  static const _cacheFvTimePrefix = 'cached_fv_time_v1_';

  final BmstuApiService apiService;

  PhysicalCultureData? _data;
  bool _isLoading = false;
  String? _errorMessage;
  SyncStatus? _syncStatus;
  String _stageUuid = '';

  FvProvider({required this.apiService});

  PhysicalCultureData? get data => _data;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  SyncStatus? get syncStatus => _syncStatus;

  int get studyPoints => _data?.studyPoints ?? 0;
  int get studyAttends => _data?.studyAttends ?? 0;
  double get pointsProgress => _data?.pointsProgress ?? 0.0;
  double get attendsProgress => _data?.attendsProgress ?? 0.0;
  List<FvRecord> get currentRecords => _data?.groups ?? [];
  String get medGroup => _data?.medGroup ?? tr('Не указана');
  String get medDate => _data?.medDate ?? '—';
  HealthPassportInfo get healthPassport =>
      _data?.healthPassportInfo() ?? const HealthPassportInfo.unknown();

  @visibleForTesting
  set dataForTest(PhysicalCultureData? value) {
    _data = value;
    notifyListeners();
  }

  Future<void> _saveFvToCache(String stageUuid, PhysicalCultureData data) async {
    try {
      await CacheStore.instance.write('$_cacheFvPrefix$stageUuid', jsonEncode(data.toJson()));
      await CacheStore.instance.write('$_cacheFvTimePrefix$stageUuid', DateTime.now().toIso8601String());
    } catch (e) {
      debugPrint('[FvProvider] Failed to cache PE data: $e');
    }
  }

  Future<PhysicalCultureData?> _loadFvFromCache(String stageUuid) async {
    try {
      final raw = await CacheStore.instance.read('$_cacheFvPrefix$stageUuid');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return PhysicalCultureData.fromJson(decoded);
    } catch (e) {
      debugPrint('[FvProvider] Corrupted PE cache ignored: $e');
      return null;
    }
  }

  Future<DateTime?> _loadCacheTimestamp(String stageUuid) async {
    try {
      final raw = await CacheStore.instance.read('$_cacheFvTimePrefix$stageUuid');
      if (raw != null) return DateTime.tryParse(raw);
    } catch (e) {
      debugPrint('[FvProvider] Failed to read PE cache time: $e');
    }
    return null;
  }

  Future<void> loadFv(String stageUuid) async {
    if (stageUuid.isEmpty) {
      _data = null;
      _isLoading = false;
      notifyListeners();
      return;
    }

    _stageUuid = stageUuid;

    // Fast offline preview
    if (_data == null) {
      final cached = await _loadFvFromCache(stageUuid);
      if (cached != null) {
        _data = cached;
        final cachedTime = await _loadCacheTimestamp(stageUuid);
        _syncStatus = SyncStatus(
          lastUpdated: cachedTime ?? DateTime.now(),
          isLive: false,
          itemCount: cached.groups.length,
          message: tr('Офлайн-режим (сохранённая копия)'),
        );
        notifyListeners();
      }
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final fv = await apiService.getPhysicalCulture(stageUuid);
      if (fv != null) {
        _data = fv;
        await _saveFvToCache(stageUuid, fv);
      } else if (_data == null) {
        final cached = await _loadFvFromCache(stageUuid);
        if (cached != null) {
          _data = cached;
        }
      }
      _syncStatus = SyncStatus(
        lastUpdated: DateTime.now(),
        isLive: true,
        itemCount: _data?.groups.length ?? 0,
      );
      _errorMessage = null;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      if (_data == null) {
        final cached = await _loadFvFromCache(stageUuid);
        if (cached != null) {
          _data = cached;
        }
      }
      final cachedTime = await _loadCacheTimestamp(stageUuid);
      _syncStatus = SyncStatus(
        lastUpdated: cachedTime ?? DateTime.now(),
        isLive: false,
        itemCount: _data?.groups.length ?? 0,
        message: _data != null
            ? tr('Офлайн-режим (сохранённая копия)')
            : tr('Ошибка обновления: {0}', [e]),
      );
      _errorMessage = _data != null ? null : e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    if (_stageUuid.isNotEmpty) {
      await loadFv(_stageUuid);
    }
  }

  void loadGuestSample() {
    _data = PhysicalCultureData.sampleGuest();
    _isLoading = false;
    notifyListeners();
  }
}
