import 'dart:async';
import 'dart:math' as math;
import '../models/centre.dart';
import 'api_service.dart';
import 'cache_service.dart';

class SyncService {
  SyncService._();
  static final instance = SyncService._();

  DateTime? _lastSync;
  bool _syncing = false;

  DateTime? get lastSync => _lastSync;
  bool get isSyncing => _syncing;

  String get syncAgoLabel {
    final t = _lastSync;
    if (t == null) return '';
    final diff = DateTime.now().difference(t);
    if (diff.inSeconds < 60) return 'Just synced';
    if (diff.inMinutes < 60) return 'Synced ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Synced ${diff.inHours}h ago';
    return 'Synced ${diff.inDays}d ago';
  }

  Future<void> init() async {
    final cached = await CacheService.instance.load(CacheKeys.allCentres);
    if (cached != null) {
      _lastSync = cached.cachedAt;
    }
    final stale = _lastSync == null ||
        DateTime.now().difference(_lastSync!) > const Duration(hours: 4);
    if (stale) {
      unawaited(syncNow());
    }
  }

  Future<void> syncNow() async {
    if (_syncing) return;
    _syncing = true;
    try {
      final centres = await ApiService().getAllCentres();
      await CacheService.instance.save(
        CacheKeys.allCentres,
        centres.map((c) => c.toJson()).toList(),
      );
      _lastSync = DateTime.now();
    } catch (_) {
      // Silent fail — stale cache serves as offline fallback
    } finally {
      _syncing = false;
    }
  }

  Future<List<Centre>> getCentresOffline() async {
    final cached = await CacheService.instance.load(CacheKeys.allCentres);
    if (cached == null) return [];
    try {
      return (cached.data as List<dynamic>)
          .map((e) => Centre.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  List<Centre> filterByRadius(
    List<Centre> centres, {
    required double lat,
    required double lng,
    required double radiusKm,
  }) {
    return centres
        .where((c) =>
            c.lat != null &&
            c.lng != null &&
            _haversine(lat, lng, c.lat!, c.lng!) <= radiusKm)
        .toList()
      ..sort((a, b) => _haversine(lat, lng, a.lat!, a.lng!)
          .compareTo(_haversine(lat, lng, b.lat!, b.lng!)));
  }

  double _haversine(double lat1, double lng1, double lat2, double lng2) {
    const R = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180;
    final dLng = (lng2 - lng1) * math.pi / 180;
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1 * math.pi / 180) *
            math.cos(lat2 * math.pi / 180) *
            math.pow(math.sin(dLng / 2), 2);
    return R * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}
