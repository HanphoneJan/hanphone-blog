import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:hanphone_blog/core/theme/app_theme.dart';
import 'package:hanphone_blog/ui/components/markdown_view.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Markdown 在 material_ui 主题下可渲染', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) {
            // ignore: deprecated_member_use
            return MaterialUiCompatibilityBridge(
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: const Scaffold(
            body: SingleChildScrollView(
              child: MarkdownView(
                data: '# 标题\n\n正文 **加粗** 与 `code`\n\n'
                    '| 列 1 | 列 2 |\n| --- | --- |\n| a | b |\n\n'
                    '```dart\nvoid main() {}\n```',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(GptMarkdown), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
