import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FavouritesService extends ChangeNotifier {
  static final FavouritesService instance = FavouritesService._();
  FavouritesService._();

  static const _stallKey = 'fav_stalls';
  static const _centreKey = 'fav_centres';

  Set<int> _stallIds = {};
  Set<int> _centreIds = {};
  bool _loaded = false;

  Future<void> _load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    _stallIds = (prefs.getStringList(_stallKey) ?? [])
        .map(int.tryParse)
        .whereType<int>()
        .toSet();
    _centreIds = (prefs.getStringList(_centreKey) ?? [])
        .map(int.tryParse)
        .whereType<int>()
        .toSet();
    _loaded = true;
  }

  Future<void> _save(SharedPreferences prefs) async {
    await prefs.setStringList(_stallKey, _stallIds.map((e) => '$e').toList());
    await prefs.setStringList(_centreKey, _centreIds.map((e) => '$e').toList());
  }

  Future<bool> isStallSaved(int id) async {
    await _load();
    return _stallIds.contains(id);
  }

  Future<bool> isCentreSaved(int id) async {
    await _load();
    return _centreIds.contains(id);
  }

  bool isStallSavedSync(int id) => _stallIds.contains(id);
  bool isCentreSavedSync(int id) => _centreIds.contains(id);

  Future<void> toggleStall(int id) async {
    await _load();
    final prefs = await SharedPreferences.getInstance();
    if (_stallIds.contains(id)) {
      _stallIds.remove(id);
    } else {
      _stallIds.add(id);
    }
    await _save(prefs);
    notifyListeners();
  }

  Future<void> toggleCentre(int id) async {
    await _load();
    final prefs = await SharedPreferences.getInstance();
    if (_centreIds.contains(id)) {
      _centreIds.remove(id);
    } else {
      _centreIds.add(id);
    }
    await _save(prefs);
    notifyListeners();
  }

  Future<Set<int>> getSavedStallIds() async {
    await _load();
    return Set.from(_stallIds);
  }

  Future<Set<int>> getSavedCentreIds() async {
    await _load();
    return Set.from(_centreIds);
  }

  Future<void> preload() => _load();
}
