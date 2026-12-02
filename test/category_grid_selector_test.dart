import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/widgets/category_grid_selector.dart';
import 'package:expense_tracker/widgets/category_icon_badge.dart';

void main() {
  group('CategoryGridSelector Icon Size & Responsive Tests', () {
    for (final screenSize in const [
      Size(360, 640), // Small Android phone
      Size(412, 915), // Standard Android phone
      Size(600, 900), // Larger screen
    ]) {
      testWidgets('Renders enlarged 52x52 / 28px icons cleanly without overflow on ${screenSize.width.toInt()}x${screenSize.height.toInt()}', (tester) async {
        tester.view.physicalSize = screenSize;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        String selected = 'Food & Dining';

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return CategoryGridSelector(
                      selectedCategory: selected,
                      isIncome: false,
                      onSelected: (cat) => setState(() => selected = cat),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final badges = tester.widgetList<CategoryIconBadge>(find.byType(CategoryIconBadge));
        expect(badges, isNotEmpty);
        for (final badge in badges) {
          expect(badge.size, 52);
          expect(badge.iconSize, 28);
          expect(badge.borderRadius, 15);
        }

        expect(find.byIcon(Icons.check), findsOneWidget);
        expect(find.text('Bills & Utilities'), findsOneWidget);
        expect(find.text('Health & Medical'), findsOneWidget);

        await tester.tap(find.text('Bills & Utilities'));
        await tester.pumpAndSettle();
        expect(selected, 'Bills & Utilities');
        expect(find.byIcon(Icons.check), findsOneWidget);
      });
    }
  });
}
