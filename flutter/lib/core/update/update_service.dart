import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/json.dart';
import '../utils/log.dart';
import 'version.dart';

class AppRelease {
  const AppRelease({
    required this.version,
    required this.tag,
    this.name,
    this.body,
    this.htmlUrl,
    this.assets = const <ReleaseAsset>[],
  });

  final String version;
  final String tag;
  final String? name;
  final String? body;
  final String? htmlUrl;
  final List<ReleaseAsset> assets;

  String? assetUrl({required String suffix}) {
    for (final asset in assets) {
      if (asset.name.endsWith(suffix)) return asset.url;
    }
    return null;
  }
}

class ReleaseAsset {
  const ReleaseAsset({required this.name, required this.url});

  final String name;
  final String url;
}

/// 检查 GitHub Release。Flutter 版只认 `app-v` 前缀，避免和原生 APK 的 `v*` 混淆。
class UpdateService {
  const UpdateService();

  static const String _api =
      'https://api.github.com/repos/HanphoneJan/hanphone-blog/releases';

  Future<AppRelease?> check(String currentVersion) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        headers: const <String, Object>{
          'Accept': 'application/vnd.github+json',
        },
      ),
    );
    final response = await dio.get<List<dynamic>>(
      _api,
      queryParameters: <String, Object?>{'per_page': 30},
    );
    final releases = response.data ?? const <dynamic>[];
    AppRelease? best;
    for (final raw in releases) {
      if (raw is! Map) continue;
      final json = asMap(raw);
      final tag = asString(json['tag_name']) ?? '';
      if (!tag.startsWith('app-v')) continue;
      final version = tag.substring('app-v'.length);
      if (!isNewerVersion(version, currentVersion)) continue;

      final assets = <ReleaseAsset>[];
      final rawAssets = json['assets'];
      if (rawAssets is List) {
        for (final item in rawAssets) {
          if (item is! Map) continue;
          final asset = asMap(item);
          final name = asString(asset['name']);
          final url = asString(asset['browser_download_url']);
          if (name != null && url != null) {
            assets.add(ReleaseAsset(name: name, url: url));
          }
        }
      }

      final release = AppRelease(
        version: version,
        tag: tag,
        name: asString(json['name']),
        body: asString(json['body']),
        htmlUrl: asString(json['html_url']),
        assets: assets,
      );
      if (best == null || compareVersions(release.version, best.version) > 0) {
        best = release;
      }
    }
    AppLog.d('update check: current=$currentVersion latest=${best?.version}');
    return best;
  }
}

final Provider<UpdateService> updateServiceProvider = Provider<UpdateService>(
  (ref) => const UpdateService(),
);
