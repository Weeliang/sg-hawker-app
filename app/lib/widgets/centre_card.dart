import 'package:flutter/material.dart';
import '../models/centre.dart';
import '../theme/app_colors.dart';

class CentreCard extends StatelessWidget {
  final Centre centre;
  final VoidCallback onTap;

  const CentreCard({super.key, required this.centre, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final distanceText = centre.distanceKm == null
        ? null
        : centre.distanceKm! < 1
            ? '${(centre.distanceKm! * 1000).round()} m'
            : '${centre.distanceKm!.toStringAsFixed(1)} km';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Material(
        // 60% neutral — pure white card surface
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              // 30% structural — warm gray border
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
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 10% accent — brand gradient avatar
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        theme.colorScheme.primary,
                        theme.colorScheme.secondary,
                      ],
                    ),
                  ),
                  child: const Center(
                    child: Text('🏛️', style: TextStyle(fontSize: 28)),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 30% structural — primary heading
                      Text(
                        centre.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      // 30% structural — secondary address text
                      if (centre.address != null)
                        Text(
                          centre.address!,
                          style: theme.textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      const SizedBox(height: 10),
                      // Pill badges
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          // SEMANTIC warning — renovation notice
                          if (centre.isUnderRenovation)
                            _pill(
                              emoji: '🚧',
                              label: centre.renovationExpectedReopen != null
                                  ? 'Renovation · reopens ${centre.renovationExpectedReopen}'
                                  : 'Under Renovation',
                              color: AppColors.warningContainer,
                              textColor: AppColors.onWarningContainer,
                            ),
                          // 10% accent — stall count
                          if (centre.totalStalls != null)
                            _pill(
                              icon: Icons.restaurant_outlined,
                              label: '${centre.totalStalls} stalls',
                              color: theme.colorScheme.primaryContainer,
                              textColor: theme.colorScheme.onPrimaryContainer,
                            ),
                          // distance
                          if (distanceText != null)
                            _pill(
                              icon: Icons.near_me_outlined,
                              label: distanceText,
                              color: theme.colorScheme.secondaryContainer,
                              textColor: theme.colorScheme.onSecondaryContainer,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                // 30% structural — chevron
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(Icons.chevron_right,
                      color: theme.colorScheme.onSurfaceVariant, size: 22),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill({
    IconData? icon,
    String? emoji,
    required String label,
    required Color color,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (emoji != null) ...[
            Text(emoji, style: const TextStyle(fontSize: 11)),
            const SizedBox(width: 4),
          ] else if (icon != null) ...[
            Icon(icon, size: 12, color: textColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}
