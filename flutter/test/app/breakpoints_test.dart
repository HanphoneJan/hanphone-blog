import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/app/breakpoints.dart';

void main() {
  test('三档断点边界', () {
    expect(breakpointOf(0), AppBreakpoint.compact);
    expect(breakpointOf(639.9), AppBreakpoint.compact);
    expect(breakpointOf(640), AppBreakpoint.medium);
    expect(breakpointOf(1023.9), AppBreakpoint.medium);
    expect(breakpointOf(1024), AppBreakpoint.expanded);
    expect(breakpointOf(1920), AppBreakpoint.expanded);
  });

  test('布局属性', () {
    expect(AppBreakpoint.compact.showsSidebar, isFalse);
    expect(AppBreakpoint.medium.showsSidebar, isTrue);
    expect(AppBreakpoint.expanded.isExpanded, isTrue);
    expect(AppBreakpoint.expanded.contentMaxWidth, greaterThan(760));
  });
}
