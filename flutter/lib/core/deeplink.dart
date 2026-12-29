import 'generated/app_domains.dart';

/// 深链解析（纯函数，便于单测）。
///
/// 覆盖与 Android 原生一致的入口：
/// - `https://hanphone.cn/blog/12`
/// - `https://hanphone.cn/essays/#34`
/// - `https://hanphone.cn/docs/xxx`
/// - `hanphone://music`
/// - `hanphone://oauth/callback?code=...`
sealed class AppLink {
  const AppLink();
}

final class ArticleLink extends AppLink {
  const ArticleLink(this.id);
  final int id;
}

final class EssayLink extends AppLink {
  const EssayLink(this.id);
  final int id;
}

final class DocsLink extends AppLink {
  const DocsLink(this.path);
  final String path;
}

final class MusicLink extends AppLink {
  const MusicLink();
}

final class OAuthCallbackLink extends AppLink {
  const OAuthCallbackLink({required this.code, this.provider, this.error});
  final String code;
  final String? provider;
  final String? error;
}

final class SiteLink extends AppLink {
  const SiteLink(this.uri);
  final Uri uri;
}

AppLink? parseAppLink(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;

  if (uri.scheme == 'hanphone') {
    if (uri.host == 'music') return const MusicLink();
    if (uri.host == 'oauth' && uri.path == '/callback') {
      return OAuthCallbackLink(
        code: uri.queryParameters['code'] ?? '',
        provider: uri.queryParameters['provider'],
        error: uri.queryParameters['error'],
      );
    }
    return null;
  }

  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  if (uri.host != AppDomains.siteHost && uri.host != 'www.${AppDomains.siteHost}') {
    return null;
  }

  final segments = uri.pathSegments;
  if (segments.length >= 2 && segments[0] == 'blog') {
    final id = int.tryParse(segments[1]);
    if (id != null) return ArticleLink(id);
  }
  if (segments.isNotEmpty && segments[0] == 'essays') {
    final fromPath =
        segments.length >= 2 ? int.tryParse(segments[1]) : null;
    final fromFragment = int.tryParse(uri.fragment);
    final id = fromPath ?? fromFragment;
    if (id != null) return EssayLink(id);
  }
  if (segments.isNotEmpty && segments[0] == 'docs') {
    return DocsLink(segments.skip(1).join('/'));
  }
  if (segments.isNotEmpty && segments[0] == 'insight') {
    return SiteLink(uri);
  }
  return null;
}
