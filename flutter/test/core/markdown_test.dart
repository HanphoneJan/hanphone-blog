import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/utils/markdown.dart';

void main() {
  test('去掉 frontmatter', () {
    const raw = '---\ntitle: 测试\ntags: [a]\n---\n# 正文\n内容';
    expect(stripFrontmatter(raw), '# 正文\n内容');
  });

  test('保留没有 frontmatter 的正文', () {
    const raw = '# 正文\n内容';
    expect(stripFrontmatter(raw), raw);
  });

  test('CRLF 也支持', () {
    const raw = '---\r\ntitle: t\r\n---\r\n正文';
    expect(stripFrontmatter(raw), '正文');
  });

  test('ellipsize 超长截断', () {
    expect(ellipsize('一二三四五', 3), '一二三…');
    expect(ellipsize(' 短 ', 10), '短');
  });
}
