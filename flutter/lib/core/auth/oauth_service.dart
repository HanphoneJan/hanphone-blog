import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../i18n/l10n.dart';
import '../deeplink.dart';
import '../platform/link_opener.dart';
import '../utils/log.dart';
import '../../app/router.dart';
import 'auth_controller.dart';

/// 第三方登录：系统浏览器 → 服务端 https 中转页 → `hanphone://oauth/callback`
/// → `POST /oauth/app/exchange`（一次性 code，同一 code 只兑换一次）。
class OAuthService {
  OAuthService(this._ref);

  final Ref _ref;
  final AppLinks _appLinks = AppLinks();

  /// 登录页监听并展示错误（null 表示无错误）。
  final ValueNotifier<String?> lastError = ValueNotifier<String?>(null);

  StreamSubscription<Uri>? _subscription;
  final Set<String> _handledCodes = <String>{};
  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    _subscription = _appLinks.uriLinkStream.listen(
      (uri) => unawaited(_handle(uri)),
      onError: (Object error) => AppLog.w('app link stream error: $error'),
    );
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) await _handle(initial);
    } catch (error) {
      AppLog.w('read initial link failed: $error');
    }
  }

  Future<void> open(String provider) async {
    final url = Uri.parse(
      '${AppConfig.apiBase}oauth/$provider/authorize?state=app',
    );
    final ok = await _ref.read(linkOpenerProvider).open(url);
    if (!ok) {
      lastError.value = L10n.tr('无法打开浏览器，请检查系统默认浏览器');
    }
  }

  Future<void> _handle(Uri uri) async {
    final link = parseAppLink(uri.toString());
    if (link == null) return;

    // 站内深链：/blog、/essays、/docs、hanphone://music。
    final router = _ref.read(routerProvider);
    if (link is MusicLink) {
      router.push('/music');
      return;
    }
    if (link is ArticleLink) {
      router.push('/blog/${link.id}');
      return;
    }
    if (link is EssayLink) {
      router.push('/essays/${link.id}');
      return;
    }
    if (link is DocsLink) {
      router.push('/docs');
      return;
    }
    if (link is SiteLink) {
      await _ref.read(linkOpenerProvider).open(link.uri);
      return;
    }
    if (link is! OAuthCallbackLink) return;

    final error = link.error;
    if (error != null && error.isNotEmpty) {
      lastError.value = L10n.tr('授权失败：{error}', {'error': error});
      return;
    }
    if (link.code.isEmpty) return;
    if (!_handledCodes.add(link.code)) return;

    try {
      await _ref
          .read(authControllerProvider.notifier)
          .signInWithOAuthCode(link.code);
      lastError.value = null;
    } catch (exception) {
      lastError.value = exception.toString();
    }
  }

  void dispose() {
    _subscription?.cancel();
    lastError.dispose();
  }
}

final Provider<OAuthService> oauthServiceProvider = Provider<OAuthService>((
  ref,
) {
  final service = OAuthService(ref);
  unawaited(service.start());
  ref.onDispose(service.dispose);
  return service;
});
