import 'package:flutter/material.dart';
import '../config.dart';
import '../models/stall.dart';
import '../theme/app_colors.dart';
import 'grade_badge.dart';

class StallCard extends StatelessWidget {
  final Stall stall;
  final VoidCallback onTap;
  final bool showCentre;

  const StallCard({
    super.key,
    required this.stall,
    required this.onTap,
    this.showCentre = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cuisineType = stall.cuisineType;
    final cuisineLabel = cuisineType != null ? Config.cuisineLabel(cuisineType) : null;
    final cuisineEmoji = Config.cuisineEmoji(cuisineType);

    final accentColor = stall.hasGrade
        ? AppColors.forGrade(stall.safeGrade)
        : theme.colorScheme.outlineVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.colorScheme.outlineVariant),
              boxShadow: [
                BoxShadow(
                  color: AppColors.onSurface.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
              color: theme.colorScheme.surface,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(width: 5, color: accentColor),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Cuisine emoji avatar
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: Config.cuisineColor(cuisineType)
                                    .withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Center(
                                child: Text(cuisineEmoji,
                                    style: const TextStyle(fontSize: 22)),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    stall.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      height: 1.2,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (stall.unitNo != null) ...[
                                    const SizedBox(height: 2),
                                    Text(stall.unitNo!, style: theme.textTheme.bodySmall),
                                  ],
                                  if (showCentre && stall.centreName != null) ...[
                                    const SizedBox(height: 2),
                                    Row(children: [
                                      Icon(Icons.storefront_outlined,
                                          size: 11,
                                          color: theme.colorScheme.onSurfaceVariant),
                                      const SizedBox(width: 3),
                                      Expanded(
                                        child: Text(
                                          stall.centreName!,
                                          style: theme.textTheme.bodySmall,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ]),
                                  ],
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (stall.hasGrade)
                                        GradeBadge(grade: stall.safeGrade),
                                      if (cuisineLabel != null)
                                        _cuisineChip(cuisineLabel, cuisineType),
                                      if (stall.isOpenNow != null)
                                        _openChip(stall.isOpenNow!, theme),
                                      if (stall.isHalal)
                                        _dietaryBadge('☪️ Halal', const Color(0xFF006A4E), theme),
                                      if (stall.avgRating != null && stall.ratingCount > 0)
                                        _starBadge(stall.avgRating!, stall.ratingCount, theme),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right,
                                size: 20,
                                color: theme.colorScheme.onSurfaceVariant),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cuisineChip(String label, String? type) {
    final color = Config.cuisineColor(type);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Text(label,
          style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }

  Widget _openChip(bool open, ThemeData theme) {
    final bg = open ? const Color(0xFF006A4E) : theme.colorScheme.surfaceContainerHigh;
    final fg = open ? Colors.white : theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        open ? 'Open' : 'Closed',
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _dietaryBadge(String label, Color color, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(label,
          style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }

  Widget _starBadge(double avg, int count, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFFA000).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFFA000).withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('⭐', style: TextStyle(fontSize: 10)),
          const SizedBox(width: 3),
          Text(
            '${avg.toStringAsFixed(1)} ($count)',
            style: const TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFF57C00)),
          ),
        ],
      ),
    );
  }
}
