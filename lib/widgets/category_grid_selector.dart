import 'package:flutter/material.dart';
import '../models/app_category.dart';
import 'category_icon_badge.dart';

class CategoryGridSelector extends StatelessWidget {
  final String selectedCategory;
  final bool isIncome;
  final ValueChanged<String> onSelected;

  const CategoryGridSelector({
    super.key,
    required this.selectedCategory,
    required this.isIncome,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final categories = isIncome
        ? AppCategory.incomeCategories
        : AppCategory.expenseCategories;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: categories.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 12,
        crossAxisSpacing: 10,
        childAspectRatio: 0.72,
      ),
      itemBuilder: (context, index) {
        final cat = categories[index];
        final isSelected = cat.name.toLowerCase() == selectedCategory.toLowerCase();

        final tileBg = isSelected
            ? (isDark ? cat.color.withOpacity(0.18) : cat.bgColor)
            : theme.cardColor;
        final borderColor = isSelected
            ? cat.color
            : (isDark ? theme.colorScheme.outlineVariant.withOpacity(0.5) : Colors.grey.shade200);

        return GestureDetector(
          onTap: () => onSelected(cat.name),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            decoration: BoxDecoration(
              color: tileBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: borderColor,
                width: isSelected ? 2 : 1,
              ),
              boxShadow: isDark
                  ? null
                  : (isSelected
                      ? [
                          BoxShadow(
                            color: cat.color.withOpacity(0.2),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.015),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ]),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CategoryIconBadge(
                      categoryName: cat.name,
                      size: 52,
                      iconSize: 28,
                      borderRadius: 15,
                    ),
                    if (isSelected)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: Container(
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            color: cat.color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: theme.cardColor,
                              width: 1.5,
                            ),
                          ),
                          child: const Icon(
                            Icons.check,
                            size: 11,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Flexible(
                  child: Text(
                    cat.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.15,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected
                          ? cat.color
                          : theme.colorScheme.onSurface.withOpacity(0.85),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
