import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/deeplink.dart';

void main() {
  group('站内深链', () {
    test('博客详情', () {
      final link = parseAppLink('https://hanphone.cn/blog/12');
      expect(link, isA<ArticleLink>());
      expect((link! as ArticleLink).id, 12);
    });

    test('随笔 fragment', () {
      final link = parseAppLink('https://hanphone.cn/essays/#34');
      expect(link, isA<EssayLink>());
      expect((link! as EssayLink).id, 34);
    });

    test('随笔 path', () {
      final link = parseAppLink('https://hanphone.cn/essays/56');
      expect((link! as EssayLink).id, 56);
    });

    test('www 域名同样识别', () {
      expect(parseAppLink('https://www.hanphone.cn/blog/1'), isA<ArticleLink>());
    });

    test('文库', () {
      final link = parseAppLink('https://hanphone.cn/docs/blog/notes/a.md');
      expect(link, isA<DocsLink>());
      expect((link! as DocsLink).path, 'blog/notes/a.md');
    });

    test('热点聚合保留原始链接', () {
      final link = parseAppLink(
        'https://hanphone.cn/insight/?view=compare&models=a,b',
      );
      expect(link, isA<SiteLink>());
    });
  });

  group('App scheme', () {
    test('音乐库', () {
      expect(parseAppLink('hanphone://music'), isA<MusicLink>());
    });

    test('OAuth 回调', () {
      final link = parseAppLink(
        'hanphone://oauth/callback?code=abc&provider=github',
      );
      expect(link, isA<OAuthCallbackLink>());
      final callback = link! as OAuthCallbackLink;
      expect(callback.code, 'abc');
      expect(callback.provider, 'github');
    });

    test('OAuth 错误回调', () {
      final link = parseAppLink(
        'hanphone://oauth/callback?error=server_error',
      );
      expect((link! as OAuthCallbackLink).error, 'server_error');
    });
  });

  group('无效输入', () {
    test('null / 空串 / 外站 / 非数字 id', () {
      expect(parseAppLink(null), isNull);
      expect(parseAppLink(''), isNull);
      expect(parseAppLink('https://example.com/blog/1'), isNull);
      expect(parseAppLink('https://hanphone.cn/blog/abc'), isNull);
      expect(parseAppLink('ftp://hanphone.cn/blog/1'), isNull);
      expect(parseAppLink('hanphone://unknown'), isNull);
    });
  });
}
