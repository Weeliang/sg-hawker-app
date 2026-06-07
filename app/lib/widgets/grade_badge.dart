import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class GradeBadge extends StatelessWidget {
  final String? grade;
  final double fontSize;

  const GradeBadge({super.key, this.grade, this.fontSize = 11});

  @override
  Widget build(BuildContext context) {
    if (grade == null || grade!.isEmpty || grade == 'NA' || grade == 'Not Under SAFE') {
      return const SizedBox.shrink();
    }

    final (bg, label) = switch (grade!.toUpperCase()) {
      'A' => (AppColors.gradeA, 'SAFE A'),
      'B' => (AppColors.gradeB, 'SAFE B'),
      'C' => (AppColors.gradeC, 'SAFE C'),
      'SB' => (AppColors.gradeSB, 'SAFE B★'),
      _ => (AppColors.gradeNone, grade!),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: AppColors.onPrimary, // white on all grade colors
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
