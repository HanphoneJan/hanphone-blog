import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/features/placeholder/placeholder_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('占位页展示标题与说明', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PlaceholderScreen(title: '搜索', note: 'M1 实现'),
      ),
    );
    expect(find.text('搜索'), findsOneWidget);
    expect(find.text('M1 实现'), findsOneWidget);
  });
}
