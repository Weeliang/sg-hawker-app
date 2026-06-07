import 'package:flutter/material.dart';
import '../models/stall.dart';
import '../config.dart';

class CompareSheet extends StatelessWidget {
  final List<Stall> stalls;
  const CompareSheet({super.key, required this.stalls});

  static Future<void> show(BuildContext context, List<Stall> stalls) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => CompareSheet(stalls: stalls),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (_, ctrl) => Column(
        children: [
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 12),
            decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: [
                Icon(Icons.compare_arrows,
                    size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text('Compare Stalls',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              controller: ctrl,
              padding: const EdgeInsets.all(16),
              child: Table(
                border: TableBorder.all(
                    color: theme.colorScheme.outlineVariant, width: 0.5),
                columnWidths: {
                  0: const IntrinsicColumnWidth(),
                  for (int i = 1; i <= stalls.length; i++)
                    i: const FlexColumnWidth(),
                },
                children: [
                  // Header row
                  TableRow(
                    decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer),
                    children: [
                      _cell('', theme, isHeader: true),
                      for (final s in stalls)
                        _cell(s.name, theme, isHeader: true, maxLines: 2),
                    ],
                  ),
                  _row('Centre', stalls.map((s) => s.centreName ?? '—').toList(), theme),
                  _row('Unit', stalls.map((s) => s.unitNo ?? '—').toList(), theme),
                  _row('Cuisine',
                      stalls
                          .map((s) => s.cuisineType != null
                              ? Config.cuisineLabel(s.cuisineType)
                              : '—')
                          .toList(),
                      theme),
                  _row(
                      'SAFE Grade',
                      stalls
                          .map((s) => s.hasGrade ? s.safeGrade! : '—')
                          .toList(),
                      theme),
                  _row(
                      'Status',
                      stalls
                          .map((s) => s.isOpenNow == null
                              ? '?'
                              : s.isOpenNow!
                                  ? '🟢 Open'
                                  : '🔴 Closed')
                          .toList(),
                      theme),
                  _row(
                      'Rating',
                      stalls
                          .map((s) => s.avgRating != null && s.ratingCount > 0
                              ? '⭐ ${s.avgRating!.toStringAsFixed(1)} (${s.ratingCount})'
                              : '—')
                          .toList(),
                      theme),
                  _row(
                      'Dietary',
                      stalls
                          .map((s) => s.dietaryTags.isEmpty
                              ? '—'
                              : s.dietaryTags.join(', '))
                          .toList(),
                      theme),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  TableRow _row(String label, List<String> values, ThemeData theme) {
    return TableRow(children: [
      _cell(label, theme, isLabel: true),
      for (final v in values) _cell(v, theme),
    ]);
  }

  Widget _cell(String text, ThemeData theme,
      {bool isHeader = false, bool isLabel = false, int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: isHeader ? 13 : 12,
          fontWeight:
              isHeader || isLabel ? FontWeight.w700 : FontWeight.normal,
          color: isLabel
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.onSurface,
        ),
      ),
    );
  }
}
