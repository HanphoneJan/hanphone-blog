import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/ui/components/content_width.dart';

void main() {
  group('readableContentWidth', () {
    test('窄窗不低于 760', () {
      expect(readableContentWidth(800), 760);
      expect(readableContentWidth(1085), 760);
    });

    test('宽窗取窗口宽度的 70%', () {
      expect(readableContentWidth(1200), 840);
      expect(readableContentWidth(1600), 1120);
      expect(readableContentWidth(3072), closeTo(2150.4, 0.01));
    });
  });

  group('detailTopPadding', () {
    test('手机有 AppBar，固定 16', () {
      expect(detailTopPadding(400), 16);
    });

    test('桌面侧边空白放得下返回键时只留 16', () {
      expect(detailTopPadding(1200), 16);
      expect(detailTopPadding(1600), 16);
    });

    test('空白放不下返回键时让出 56', () {
      // 800 * 0.7 = 560 < 760，正文 760 宽，左右各剩 20，塞不下 40 的按钮。
      expect(contentSideMargin(800), 20);
      expect(detailTopPadding(800), 56);
    });

    test('正文 70% 宽时左右空白各 15%', () {
      expect(contentSideMargin(1200), 180);
    });
  });

  testWidgets('窗口变宽后正文随之变宽', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1.0;

    Widget host() => MaterialApp(
      home: Builder(
        builder: (context) {
          final width = MediaQuery.sizeOf(context).width;
          return Center(
            child: ContentWidth(
              maxWidth: readableContentWidth(width),
              child: const SizedBox(
                key: Key('probe'),
                width: double.infinity,
                height: 10,
              ),
            ),
          );
        },
      ),
    );

    tester.view.physicalSize = const Size(1000, 800);
    await tester.pumpWidget(host());
    final narrow = tester.getSize(find.byKey(const Key('probe'))).width;

    tester.view.physicalSize = const Size(1600, 800);
    await tester.pumpWidget(host());
    final wide = tester.getSize(find.byKey(const Key('probe'))).width;

    // ContentWidth 默认自带左右各 16 的内边距。
    expect(narrow, 760 - 32);
    expect(wide, 1120 - 32);
  });
}
