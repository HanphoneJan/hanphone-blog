import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/data/model/doc.dart';

void main() {
  test('文库 URL 逐段编码', () {
    final url = buildDocFileUrl('blog/docs/寒枫的作品集', '《风》.pdf');
    expect(
      url,
      'https://file.hanphone.cn/blog/docs/%E5%AF%92%E6%9E%AB%E7%9A%84%E4%BD%9C%E5%93%81%E9%9B%86/'
      '%E3%80%8A%E9%A3%8E%E3%80%8B.pdf',
    );
  });

  test('filename 带子目录时只取最后一段', () {
    final url = buildDocFileUrl('blog/docs', 'sub/notes.md');
    expect(url, 'https://file.hanphone.cn/blog/docs/notes.md');
  });

  test('namespace 为空时回退 blog/docs', () {
    expect(
      buildDocFileUrl('', 'a.md'),
      'https://file.hanphone.cn/blog/docs/a.md',
    );
  });

  test('目录层级按 docNamespace 解析', () {
    const doc = Doc(
      docId: 'x',
      docNamespace: 'blog/docs/寒枫的作品集',
      filename: '《风》.pdf',
      fileType: '.pdf',
    );
    expect(doc.folderSegments, <String>['寒枫的作品集']);
    expect(doc.isMarkdown, isFalse);
    expect(doc.typeLabel, 'PDF');
  });

  test('顶层文件没有目录层级', () {
    const doc = Doc(
      docId: 'x',
      docNamespace: 'blog/docs',
      filename: 'a.md',
      fileType: '.md',
    );
    expect(doc.folderSegments, isEmpty);
    expect(doc.isMarkdown, isTrue);
  });
}
