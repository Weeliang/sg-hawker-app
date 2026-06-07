import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class VisitEntry {
  final int stallId;
  final String stallName;
  final String? centreName;
  final DateTime visitedAt;

  const VisitEntry({
    required this.stallId,
    required this.stallName,
    this.centreName,
    required this.visitedAt,
  });

  Map<String, dynamic> toJson() => {
        'stallId': stallId,
        'stallName': stallName,
        'centreName': centreName,
        'visitedAt': visitedAt.toIso8601String(),
      };

  factory VisitEntry.fromJson(Map<String, dynamic> j) => VisitEntry(
        stallId: j['stallId'] as int,
        stallName: j['stallName'] as String,
        centreName: j['centreName'] as String?,
        visitedAt: DateTime.parse(j['visitedAt'] as String),
      );
}

class VisitLogService {
  static final instance = VisitLogService._();
  VisitLogService._();

  static const _key = 'visit_log';
  static const _maxEntries = 100;

  Future<List<VisitEntry>> getAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      final list = json.decode(raw) as List<dynamic>;
      return list
          .map((e) => VisitEntry.fromJson(e as Map<String, dynamic>))
          .toList()
        ..sort((a, b) => b.visitedAt.compareTo(a.visitedAt));
    } catch (_) {
      return [];
    }
  }

  Future<void> checkIn({
    required int stallId,
    required String stallName,
    String? centreName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = await getAll();

    final entry = VisitEntry(
      stallId: stallId,
      stallName: stallName,
      centreName: centreName,
      visitedAt: DateTime.now(),
    );

    final updated = [entry, ...existing].take(_maxEntries).toList();
    await prefs.setString(
      _key,
      json.encode(updated.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> remove(VisitEntry entry) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = await getAll();
    final updated = existing
        .where((e) =>
            !(e.stallId == entry.stallId &&
              e.visitedAt.isAtSameMomentAs(entry.visitedAt)))
        .toList();
    await prefs.setString(
      _key,
      json.encode(updated.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  String formatAgo(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${t.day}/${t.month}/${t.year}';
  }
}
