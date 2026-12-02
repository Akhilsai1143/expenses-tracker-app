import 'package:flutter/material.dart';
import '../models/app_category.dart';

class CategoryIconBadge extends StatelessWidget {
  final String categoryName;
  final double size;
  final double iconSize;
  final double borderRadius;

  const CategoryIconBadge({
    super.key,
    required this.categoryName,
    this.size = 46,
    this.iconSize = 24,
    this.borderRadius = 16,
  });

  @override
  Widget build(BuildContext context) {
    final category = AppCategory.findByName(categoryName);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark ? category.color.withOpacity(0.22) : category.bgColor,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Icon(
        category.icon,
        color: category.color,
        size: iconSize,
      ),
    );
  }
}
