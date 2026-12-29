import 'dart:ffi';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../platform/platform_capabilities.dart';
import '../utils/json.dart';
import '../utils/log.dart';
import 'version.dart';

/// 发布仓库。Flutter 版只认 `app-v` 前缀，避免和原生 APK 的 `v*` 混淆。
const String releaseRepo = 'HanphoneJan/hanphone-blog';

/// 一个可下载的更新目标：平台 + CPU 架构 + 安装包格式。
///
/// 资产名是**可推导**的（`tool/release_manifest.dart` 与打包脚本共用同一规则）：
/// `hanphone-blog_<版本>_<os>-<arch>[-<form>].<ext>`，
/// 例如 `hanphone-blog_1.1.3_android-arm64.apk`、
/// `hanphone-blog_1.1.3_windows-amd64-setup.exe`。
///
/// 这样即使 GitHub 的 Release 列表接口挂了、只能拿到 tag，
/// 也能直接拼出下载地址，不用靠「资产列表里第一个 .apk」这种脆弱逻辑。
class UpdateTarget {
  const UpdateTarget({
    required this.os,
    required this.arch,
    required this.extension,
    this.form,
    this.fallbackExtensions = const <String>[],
  });

  /// android / linux / windows / macos
  final String os;

  /// arm64 / armv7 / amd64；未知架构为 null。
  final String? arch;

  final String extension;
  final String? form;

  /// 主格式不存在时的备选格式（如 Windows 的 zip、Linux 的 AppImage/rpm）。
  final List<String> fallbackExtensions;

  String canonicalName(String version) {
    final platform = arch == null ? os : '$os-$arch';
    final suffix = form == null ? '' : '-$form';
    return 'hanphone-blog_${version}_$platform$suffix.$extension';
  }

  List<String> get extensions => <String>[extension, ...fallbackExtensions];
}

/// 把运行平台与 ABI 映射成更新目标；不支持自更新的平台返回 null。
UpdateTarget? updateTargetFor(HostPlatform platform, String? abi) {
  final arch = switch (abi) {
    'arm64' => 'arm64',
    'arm' => 'armv7',
    'x64' => 'amd64',
    _ => null,
  };
  // Android 的 64 位 ABI 是 arm64-v8a，资产名用 armv8，与 armv7 对齐。
  final androidArch = arch == 'arm64' ? 'armv8' : arch;
  return switch (platform) {
    HostPlatform.android => UpdateTarget(
      os: 'android',
      arch: androidArch,
      extension: 'apk',
    ),
    HostPlatform.linux => UpdateTarget(
      os: 'linux',
      arch: arch,
      extension: 'deb',
      fallbackExtensions: const <String>['AppImage', 'rpm'],
    ),
    HostPlatform.windows => UpdateTarget(
      os: 'windows',
      arch: arch,
      extension: 'exe',
      form: 'setup',
      fallbackExtensions: const <String>['zip'],
    ),
    HostPlatform.macOS => UpdateTarget(
      os: 'macos',
      arch: arch,
      extension: 'dmg',
    ),
    HostPlatform.iOS || HostPlatform.unknown => null,
  };
}

/// Release 页面里的更新说明区间。
///
/// Release 正文 = changelog 标记块 + 自动生成的下载表/校验信息；App 内只展示
/// 标记块，避免把 HTML 表格塞进更新弹窗。
String releaseChangelog(String body) {
  const begin = '<!-- hanphone:changelog:begin -->';
  const end = '<!-- hanphone:changelog:end -->';
  final start = body.indexOf(begin);
  final stop = body.indexOf(end);
  if (start >= 0 && stop > start) {
    return body.substring(start + begin.length, stop).trim();
  }
  return body.trim();
}

class AppRelease {
  const AppRelease({
    required this.version,
    required this.tag,
    this.name,
    this.body,
    this.htmlUrl,
    this.assets = const <ReleaseAsset>[],
    this.force = false,
  });

  /// 当前版本低于站点 `update-policy.json` 的 `minVersion` 时为 true：弹窗不可关闭。
  AppRelease copyWithForce(bool value) => AppRelease(
    version: version,
    tag: tag,
    name: name,
    body: body,
    htmlUrl: htmlUrl,
    assets: assets,
    force: value,
  );

  final bool force;

  final String version;
  final String tag;
  final String? name;
  final String? body;
  final String? htmlUrl;
  final List<ReleaseAsset> assets;

  String? assetUrl({required String suffix}) {
    return assetUrlFor(suffix: suffix);
  }

  /// 按当前平台/架构选安装包：
  /// 1. 规范资产名（可推导）优先；
  /// 2. 旧命名按扩展名 + 架构词匹配；
  /// 3. 拿不到资产列表（atom 兜底）时按规范名直接拼下载地址。
  String? urlFor(UpdateTarget target) {
    final canonical = target.canonicalName(version).toLowerCase();
    for (final asset in assets) {
      if (asset.name.toLowerCase() == canonical) return asset.url;
    }
    for (final suffix in target.extensions) {
      final url = assetUrlFor(suffix: suffix, arch: target.arch);
      if (url != null) return url;
    }
    if (assets.isEmpty) return downloadUrl(target.canonicalName(version));
    return null;
  }

  /// Release 资产的固定下载地址，不经过 API。
  String downloadUrl(String name) =>
      'https://github.com/$releaseRepo/releases/download/$tag/$name';

  /// 校验和清单地址：`SHA256SUMS-<版本>.txt`（与 `tool/release_manifest.dart` 生成的一致）
  String checksumUrl() => downloadUrl('SHA256SUMS-$version.txt');

  /// 按当前进程的 CPU 架构优先选择资产；没有架构后缀时回退到第一个匹配项。
  String? assetUrlFor({required String suffix, String? arch}) {
    final matching = <ReleaseAsset>[
      for (final asset in assets)
        if (asset.name.endsWith(suffix)) asset,
    ];
    if (matching.isEmpty) return null;
    if (arch == null) return matching.first.url;

    final needles = switch (arch) {
      // armv8 是 Android 侧的名字，旧版本资产仍用 arm64，两者都要认。
      'armv8' => const <String>['armv8', 'arm64', 'aarch64'],
      'arm64' => const <String>['arm64', 'aarch64'],
      'arm' => const <String>['armv7', 'armeabi'],
      'x64' => const <String>['x86_64', 'amd64', 'x64'],
      'ia32' => const <String>['i386', 'x86'],
      _ => const <String>[],
    };
    for (final asset in matching) {
      final name = asset.name.toLowerCase();
      if (needles.any(name.contains)) return asset.url;
    }
    // 没有对应架构包时优先用 universal，而不是随便拿第一个架构包。
    for (final asset in matching) {
      if (asset.name.toLowerCase().contains('universal')) return asset.url;
    }
    // 单架构包（名称里没有任何架构标记）可以安全回退；
    // 有架构标记但都不匹配时返回 null —— arm64 手机绝不能下到 amd64 包。
    final tagged = matching.any(
      (asset) => _archTokens.any(asset.name.toLowerCase().contains),
    );
    return tagged ? null : matching.first.url;
  }
}

const List<String> _archTokens = <String>[
  'armv8',
  'arm64',
  'aarch64',
  'armv7',
  'armeabi',
  'amd64',
  'x86_64',
  'x64',
  'i386',
  'universal',
];

class ReleaseAsset {
  const ReleaseAsset({required this.name, required this.url});

  final String name;
  final String url;
}

/// 检查 GitHub Release。Flutter 版只认 `app-v` 前缀，避免和原生 APK 的 `v*` 混淆。
///
/// 先查 Release 列表接口；列表为空/请求失败时退回 `releases.atom` 订阅源。
/// 2026-12 实测：批量删除 Release 后 GitHub 的列表索引会失步（页面与 REST 都返回空），
/// 但 atom 与直接 tag URL 仍然正常，atom 兜底能保证更新检查不跟着一起坏掉。
class UpdateService {
  const UpdateService();

  static const String _api =
      'https://api.github.com/repos/$releaseRepo/releases';
  static const String _atom = 'https://github.com/$releaseRepo/releases.atom';

  Future<AppRelease?> check(String currentVersion) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 30),
        headers: const <String, Object>{
          'Accept': 'application/vnd.github+json',
        },
      ),
    );
    AppRelease? best;
    Object? apiError;
    try {
      best = await _fromApi(dio, currentVersion);
    } catch (error) {
      apiError = error;
      AppLog.w('update list api failed, falling back to atom', error);
    }
    if (best == null) {
      try {
        best = await _fromAtom(dio, currentVersion);
      } catch (error) {
        AppLog.w('update atom failed', error);
        final reason =
            _networkReason(error) ?? _networkReason(apiError) ?? '网络异常';
        throw UpdateException('检查更新失败：$reason');
      }
    }
    if (best != null) {
      final forced = await _forceRequired(dio, currentVersion);
      if (forced) best = best.copyWithForce(true);
    }
    AppLog.d(
      'update check: current=$currentVersion latest=${best?.version} force=${best?.force}',
    );
    return best;
  }

  /// 读站点的 `update-policy.json`：当前版本低于 `flutter.minVersion` 就要求强制更新。
  /// 读不到一律返回 false —— 网络问题不该把用户锁在弹窗里。
  Future<bool> _forceRequired(Dio dio, String currentVersion) async {
    try {
      final response = await dio.get<dynamic>(
        AppConfig.updatePolicyUrl,
        options: Options(responseType: ResponseType.json),
      );
      final policy = asMap(response.data);
      final flutterPolicy = asMap(policy['flutter']);
      final minVersion = asString(flutterPolicy['minVersion']) ?? '';
      return minVersion.isNotEmpty &&
          isNewerVersion(minVersion, currentVersion);
    } catch (error) {
      AppLog.w('update policy fetch failed', error);
      return false;
    }
  }

  Future<AppRelease?> _fromApi(Dio dio, String currentVersion) async {
    final response = await dio.get<List<dynamic>>(
      _api,
      queryParameters: <String, Object?>{'per_page': 30},
    );
    final releases = response.data ?? const <dynamic>[];
    AppRelease? best;
    for (final raw in releases) {
      if (raw is! Map) continue;
      final json = asMap(raw);
      if (json['draft'] == true || json['prerelease'] == true) continue;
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
    return best;
  }

  /// 订阅源只有 GitHub 最新的 10 条，且不带资产列表与正文。
  /// tag 仍可解析，下载地址按规范资产名推导。
  Future<AppRelease?> _fromAtom(Dio dio, String currentVersion) async {
    final response = await dio.get<String>(
      _atom,
      options: Options(responseType: ResponseType.plain),
    );
    final tags = releaseTagsFromAtom(response.data ?? '');
    AppRelease? best;
    for (final tag in tags) {
      final version = tag.substring('app-v'.length);
      if (!isNewerVersion(version, currentVersion)) continue;
      final release = AppRelease(
        version: version,
        tag: tag,
        htmlUrl: 'https://github.com/$releaseRepo/releases/tag/$tag',
      );
      if (best == null || compareVersions(version, best.version) > 0) {
        best = release;
      }
    }
    return best;
  }
}

/// 从 `releases.atom` 里提取 `app-v*` 的 tag（纯函数，便于单测）。
Set<String> releaseTagsFromAtom(String feed) {
  final pattern = RegExp(
    r'href="https://github\.com/[^"]+/releases/tag/([^"]+)"',
  );
  return <String>{
    for (final match in pattern.allMatches(feed))
      if ((match.group(1) ?? '').startsWith('app-v')) match.group(1)!,
  };
}

final Provider<UpdateService> updateServiceProvider = Provider<UpdateService>(
  (ref) => const UpdateService(),
);

/// 当前进程的 ABI 名称，用于选择按架构拆分的更新包。
String? currentAbiName() {
  return switch (Abi.current()) {
    Abi.androidArm || Abi.iosArm || Abi.linuxArm => 'arm',
    Abi.androidArm64 ||
    Abi.iosArm64 ||
    Abi.iosArm64e ||
    Abi.linuxArm64 ||
    Abi.macosArm64 ||
    Abi.macosArm64e ||
    Abi.windowsArm64 => 'arm64',
    Abi.androidX64 ||
    Abi.iosX64 ||
    Abi.linuxX64 ||
    Abi.macosX64 ||
    Abi.windowsX64 => 'x64',
    Abi.androidIA32 || Abi.linuxIA32 || Abi.windowsIA32 => 'ia32',
    _ => null,
  };
}

/// 更新流程里的可读错误（消息已经面向用户，不要再包一层技术异常文本）。
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 把 Dio/平台异常转成用户可读的错误原因；已是 [UpdateException] 时原样返回消息。
String describeUpdateError(Object error) {
  if (error is UpdateException) return error.message;
  return _networkReason(error) ?? '$error';
}

String? _networkReason(Object? error) {
  if (error == null) return null;
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return '网络连接超时，请重试';
      case DioExceptionType.connectionError:
        return '无法连接服务器，请检查网络';
      case DioExceptionType.badCertificate:
        return '安全连接失败，请检查网络或系统时间';
      case DioExceptionType.badResponse:
        final code = error.response?.statusCode;
        return code == null ? '服务器响应异常' : 'HTTP $code';
      case DioExceptionType.cancel:
        return '请求已取消';
      case DioExceptionType.unknown:
        break;
    }
  }
  final detail = error is DioException ? '${error.error ?? error}' : '$error';
  final text = detail.toLowerCase();
  if (text.contains('timeout') || text.contains('timed out')) {
    return '网络连接超时，请重试';
  }
  if (text.contains('failed host lookup') ||
      text.contains('nodename nor servname') ||
      text.contains('no address associated')) {
    return '无法解析服务器地址，请检查网络';
  }
  if (text.contains('connection refused') ||
      text.contains('failed to connect')) {
    return '无法连接服务器，请检查网络';
  }
  if (text.contains('handshake') || text.contains('certificate')) {
    return '安全连接失败，请检查网络或系统时间';
  }
  if (text.contains('connection reset') ||
      text.contains('connection closed') ||
      text.contains('socket')) {
    return '网络连接中断，请检查网络';
  }
  return null;
}

/// 解析 `SHA256SUMS-<版本>.txt`（与 `sha256sum` 输出兼容）里某个文件名的摘要。
///
/// 支持两种行格式：`<hash>  <name>` 与 `<hash> *<name>`（二进制模式标记）。
/// 找不到该文件名返回 null —— 调用方必须把 null 当成「拒绝安装」，不能放行。
String? parseSha256Sums(String text, String fileName) {
  final wanted = fileName.trim();
  if (wanted.isEmpty) return null;
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final match = _sha256LinePattern.firstMatch(line);
    if (match == null) continue;
    if (match.group(2)!.trim() == wanted) return match.group(1)!.toLowerCase();
  }
  return null;
}

final RegExp _sha256LinePattern = RegExp(r'^([0-9a-fA-F]{64})\s+\*?(.+)$');

/// 从 GitHub Release 取校验和清单，返回指定安装包的 SHA-256。
///
/// 网络失败会重试；最终仍失败时抛出带真实原因的 [UpdateException]（网络超时/HTTP 状态等），
/// 只有清单本身为空、格式异常或缺少目标文件名时才提示对应的校验和问题。
Future<String> fetchReleaseSha256(
  AppRelease release,
  String fileName, {
  Dio? dio,
  int maxAttempts = 3,
  Duration retryDelay = const Duration(seconds: 1),
}) async {
  final client =
      dio ??
      Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
  final url = release.checksumUrl();
  for (var attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      final response = await client.get<String>(
        url,
        options: Options(responseType: ResponseType.plain),
      );
      final text = response.data ?? '';
      final digest = parseSha256Sums(text, fileName);
      if (digest != null) return digest;
      if (text.trim().isEmpty) {
        throw const UpdateException('校验和清单为空，已拒绝安装');
      }
      final hasValidLine = text.split('\n').any((raw) {
        final line = raw.trim();
        return line.isNotEmpty &&
            !line.startsWith('#') &&
            _sha256LinePattern.hasMatch(line);
      });
      if (!hasValidLine) {
        throw const UpdateException('校验和清单格式异常，已拒绝安装');
      }
      throw UpdateException('校验和清单中没有 $fileName 的摘要，已拒绝安装');
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final retryable = status == null
          ? error.type != DioExceptionType.cancel
          : status == 429 || status >= 500;
      if (!retryable || attempt >= maxAttempts) {
        final reason = status != null
            ? 'HTTP $status'
            : (_networkReason(error) ?? '网络异常');
        throw UpdateException('获取校验和失败：$reason');
      }
      if (retryDelay > Duration.zero) {
        await Future<void>.delayed(retryDelay * attempt);
      }
    }
  }
  throw const UpdateException('获取校验和失败：网络异常');
}
