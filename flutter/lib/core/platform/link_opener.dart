import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/log.dart';

/// 打开外链。桌面与移动端都交给系统浏览器 / 默认程序。
abstract interface class LinkOpener {
  Future<bool> open(Uri uri);
}

class SystemLinkOpener implements LinkOpener {
  const SystemLinkOpener();

  @override
  Future<bool> open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error, stackTrace) {
      AppLog.w('open link failed: $uri', error, stackTrace);
      return false;
    }
  }
}

final Provider<LinkOpener> linkOpenerProvider = Provider<LinkOpener>(
  (ref) => const SystemLinkOpener(),
);
