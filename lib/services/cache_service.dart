import 'cache_store.dart';
import '../l10n/l10n.dart';

class CacheStats {
  final int totalSizeBytes;
  final int entryCount;

  const CacheStats({required this.totalSizeBytes, required this.entryCount});

  String get formattedTotalSize {
    if (totalSizeBytes < 1024) return tr('{0} Б', [totalSizeBytes]);
    if (totalSizeBytes < 1024 * 1024) {
      return tr('{0} КБ', [(totalSizeBytes / 1024).toStringAsFixed(1)]);
    }
    return tr('{0} МБ', [(totalSizeBytes / (1024 * 1024)).toStringAsFixed(2)]);
  }
}

/// What the settings screen shows and clears: the downloaded data in [CacheStore].
class AppCacheManager {
  static final AppCacheManager instance = AppCacheManager._();
  AppCacheManager._();

  Future<CacheStats> getStats() async {
    final sizes = await CacheStore.instance.sizes();
    return CacheStats(
      totalSizeBytes: sizes.values.fold(0, (sum, size) => sum + size),
      // A value and its timestamp are one entry
      entryCount: sizes.keys.where((k) => !k.contains('_time_')).length,
    );
  }

  Future<void> clearAll() => CacheStore.instance.clear();
}
