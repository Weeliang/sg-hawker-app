import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class CacheService {
  static final CacheService instance = CacheService._();
  CacheService._();

  Future<void> save(String key, dynamic data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, json.encode({
      'data': data,
      'cachedAt': DateTime.now().toIso8601String(),
    }));
  }

  Future<({dynamic data, DateTime cachedAt})?> load(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return null;
    try {
      final map = json.decode(raw) as Map<String, dynamic>;
      return (
        data: map['data'],
        cachedAt: DateTime.parse(map['cachedAt'] as String),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clear(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}

class CacheKeys {
  static const nearbyCentres = 'cache_nearby_centres';
  static const allCentres = 'cache_all_centres';
}
