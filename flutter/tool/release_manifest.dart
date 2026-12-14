// 生成发布清单与校验和，供 GitHub Release 上传和客户端更新使用。
//
//   dart run tool/release_manifest.dart
//   dart run tool/release_manifest.dart --input build/package --tag app-v1.1.3
//
// 产出（默认写回 --input 目录）：
//   manifest.json            资产清单：版本、tag、commit、sha256、size、os、arch、form
//   SHA256SUMS-<版本>.txt    与 `sha256sum -c` 兼容的校验和
//
// 资产命名是**唯一规则**，客户端 `lib/core/update/update_service.dart`
// 与打包脚本都按它推导下载地址：
//   hanphone-blog_<版本>_<os>-<arch>[-<form>].<ext>
// 例如：
//   hanphone-blog_1.1.3_android-arm64.apk
//   hanphone-blog_1.1.3_linux-amd64.rpm
//   hanphone-blog_1.1.3_windows-amd64-setup.exe
//   hanphone-blog_1.1.3_windows-amd64-portable.zip
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

final RegExp _assetPattern = RegExp(
  r'^hanphone-blog_(\d+\.\d+\.\d+)_(android|linux|windows|macos)'
  r'-([a-z0-9]+)(?:-([a-z]+))?\.(apk|deb|rpm|AppImage|zip|exe|dmg)$',
);

const Map<String, int> _osOrder = <String, int>{
  'android': 0,
  'linux': 1,
  'windows': 2,
  'macos': 3,
};

class _Options {
  String input = 'build/package';
  String? output;
  String? tag;
  String? commit;
  String? version;
  bool strict = false;

  /// 发布时要求 12 个安装包全部齐全（缺 arm64 直接失败）。
  bool requireRelease = false;

  /// 只校验已存在的 manifest.json，不扫描目录、不重新生成。
  String? checkManifest;

  /// 生成 FlClash 风格 Release 页面正文（changelog + 按系统下载表）。
  String? releaseBody;

  /// 正文里的 changelog 片段（`docs/releases/<tag>.md`）。
  String? changelog;

  /// GitHub 仓库（owner/name），用于拼 Release 下载地址。
  String repo = 'HanphoneJan/hanphone-blog';
}

class _Artifact {
  _Artifact({
    required this.name,
    required this.version,
    required this.os,
    required this.arch,
    required this.form,
    required this.sha256,
    required this.size,
  });

  final String name;
  final String version;
  final String os;
  final String arch;
  final String? form;
  final String sha256;
  final int size;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'sha256': sha256,
    'size': size,
    'os': os,
    'arch': arch,
    'form': form,
  };
}

Future<void> main(List<String> args) async {
  final options = _parseArgs(args);

  if (options.checkManifest != null) {
    _checkManifest(File(options.checkManifest!), options);
    return;
  }

  final input = Directory(options.input);
  if (!input.existsSync()) {
    _fail('找不到输入目录：${input.path}');
  }

  final version = options.version ?? _versionFromPubspec();
  final artifacts = <_Artifact>[];
  final skipped = <String>[];
  for (final entity in input.listSync(recursive: true)) {
    if (entity is! File) continue;
    final name = entity.uri.pathSegments.last;
    final match = _assetPattern.firstMatch(name);
    if (match == null) {
      // 只关心自家发布资产：CI 里的 app-debug.apk 之类不算漏命名。
      final looksOurs = name.startsWith('hanphone-blog');
      final looksRelease =
          name.endsWith('.apk') ||
          name.endsWith('.deb') ||
          name.endsWith('.rpm') ||
          name.endsWith('.AppImage') ||
          name.endsWith('.zip') ||
          name.endsWith('.exe') ||
          name.endsWith('.dmg');
      if (looksOurs && looksRelease) skipped.add(name);
      continue;
    }
    final fileVersion = match.group(1)!;
    if (fileVersion != version) {
      _fail('$name 的版本是 $fileVersion，与 $version 不一致');
    }
    artifacts.add(
      _Artifact(
        name: name,
        version: fileVersion,
        os: match.group(2)!,
        arch: _normalizeArch(match.group(3)!),
        form: match.group(4),
        sha256: await _sha256(entity),
        size: entity.lengthSync(),
      ),
    );
  }

  if (artifacts.isEmpty) {
    _fail('${input.path} 里没有符合命名规则的发布资产，检查打包脚本输出名');
  }
  if (options.strict && skipped.isNotEmpty) {
    _fail(
      '以下资产不符合命名规则，--strict 下拒绝生成不完整的清单：'
      '${skipped.join(', ')}',
    );
  }
  if (options.requireRelease) {
    _requireReleaseAssets(<String>[
      for (final artifact in artifacts) artifact.name,
    ], version);
  }
  artifacts.sort((a, b) {
    final byOs = (_osOrder[a.os] ?? 99).compareTo(_osOrder[b.os] ?? 99);
    if (byOs != 0) return byOs;
    final byArch = a.arch.compareTo(b.arch);
    if (byArch != 0) return byArch;
    return a.name.compareTo(b.name);
  });

  final tag = options.tag ?? 'app-v$version';
  final commit = options.commit ?? _gitCommit();
  final output = Directory(options.output ?? options.input)
    ..createSync(recursive: true);

  final manifest = <String, Object?>{
    'schema': 1,
    'version': version,
    'tag': tag,
    'commit': commit,
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'artifacts': <Object?>[for (final artifact in artifacts) artifact.toJson()],
  };
  final manifestFile = File('${output.path}/manifest.json');
  manifestFile.writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
  );

  final sums = StringBuffer();
  for (final artifact in artifacts) {
    sums.writeln('${artifact.sha256}  ${artifact.name}');
  }
  final sumsFile = File('${output.path}/SHA256SUMS-$version.txt');
  sumsFile.writeAsStringSync(sums.toString());

  stdout.writeln('version: $version  tag: $tag  commit: $commit');
  for (final artifact in artifacts) {
    final form = artifact.form == null ? '' : ' (${artifact.form})';
    stdout.writeln(
      '  ${artifact.os}/${artifact.arch}$form  ${artifact.name}'
      '  ${_humanSize(artifact.size)}',
    );
  }
  if (skipped.isNotEmpty) {
    stdout.writeln('跳过不符合命名规则的资产：${skipped.join(', ')}');
  }
  stdout.writeln('manifest: ${manifestFile.path}');
  stdout.writeln('checksums: ${sumsFile.path}');

  if (options.releaseBody != null) {
    final changelogPath = options.changelog;
    if (changelogPath == null) {
      _fail('--release-body 需要同时提供 --changelog <docs/releases/<tag>.md>');
    }
    final changelogFile = File(changelogPath);
    if (!changelogFile.existsSync()) {
      _fail('找不到发布说明：$changelogPath');
    }
    final body = _releasePage(
      artifacts: artifacts,
      version: version,
      tag: tag,
      repo: options.repo,
      changelog: changelogFile.readAsStringSync(),
    );
    File(options.releaseBody!).writeAsStringSync(body);
    stdout.writeln('release page: ${options.releaseBody}');
  }
}

_Options _parseArgs(List<String> args) {
  final options = _Options();
  for (var index = 0; index < args.length; index++) {
    final arg = args[index];
    String next() {
      if (index + 1 >= args.length) _fail('$arg 缺少参数值');
      return args[++index];
    }

    switch (arg) {
      case '--input':
        options.input = next();
      case '--output':
        options.output = next();
      case '--tag':
        options.tag = next();
      case '--commit':
        options.commit = next();
      case '--version':
        options.version = next();
      case '--strict':
        options.strict = true;
      case '--require-release':
        options.requireRelease = true;
      case '--check-manifest':
        options.checkManifest = next();
      case '--release-body':
        options.releaseBody = next();
      case '--changelog':
        options.changelog = next();
      case '--repo':
        options.repo = next();
      case '--help' || '-h':
        stdout.writeln(
          '用法: dart run tool/release_manifest.dart '
          '[--input build/package] [--output DIR] [--tag app-v1.1.4] '
          '[--commit SHA] [--version 1.1.4] [--strict] [--require-release]',
        );
        stdout.writeln(
          '校验已有清单: dart run tool/release_manifest.dart '
          '--check-manifest manifest.json --tag app-v1.1.4 --require-release',
        );
        stdout.writeln(
          '生成发布页: dart run tool/release_manifest.dart --input dist '
          '--tag app-v1.1.4 --version 1.1.4 --changelog docs/releases/app-v1.1.4.md '
          '--release-body dist/release-body.md',
        );
        exit(0);
      default:
        _fail('未知参数：$arg');
    }
  }
  return options;
}

/// 发布必需资产：Android 三 ABI、Linux amd64/arm64 三格式、Windows amd64 两种安装包、Windows arm64 zip。
const List<({String os, String arch, String suffix})> _releaseAssets =
    <({String os, String arch, String suffix})>[
      (os: 'android', arch: 'armv8', suffix: '.apk'),
      (os: 'android', arch: 'armv7', suffix: '.apk'),
      (os: 'android', arch: 'amd64', suffix: '.apk'),
      (os: 'linux', arch: 'amd64', suffix: '.deb'),
      (os: 'linux', arch: 'amd64', suffix: '.rpm'),
      (os: 'linux', arch: 'amd64', suffix: '.AppImage'),
      (os: 'linux', arch: 'arm64', suffix: '.deb'),
      (os: 'linux', arch: 'arm64', suffix: '.rpm'),
      (os: 'linux', arch: 'arm64', suffix: '.AppImage'),
      (os: 'windows', arch: 'amd64', suffix: '-setup.exe'),
      (os: 'windows', arch: 'amd64', suffix: '-portable.zip'),
      (os: 'windows', arch: 'arm64', suffix: '-portable.zip'),
    ];

/// 发布页里的下载按钮（与 1.1.3 的 FlClash 风格保持一致）。
const List<
  ({
    String os,
    String arch,
    String suffix,
    String label,
    String badge,
    String color,
    String logo,
  })
>
_releaseButtons =
    <
      ({
        String os,
        String arch,
        String suffix,
        String label,
        String badge,
        String color,
        String logo,
      })
    >[
      (
        os: 'android',
        arch: 'armv8',
        suffix: '.apk',
        label: 'APK',
        badge: 'ARMv8',
        color: '168039',
        logo: 'android',
      ),
      (
        os: 'android',
        arch: 'armv7',
        suffix: '.apk',
        label: 'APK',
        badge: 'ARMv7',
        color: '45bf55',
        logo: 'android',
      ),
      (
        os: 'android',
        arch: 'amd64',
        suffix: '.apk',
        label: 'APK',
        badge: 'x64',
        color: '96ed89',
        logo: 'android',
      ),
      (
        os: 'windows',
        arch: 'amd64',
        suffix: '-setup.exe',
        label: 'Setup',
        badge: 'x64',
        color: '2d7d9a',
        logo: 'windows',
      ),
      (
        os: 'windows',
        arch: 'amd64',
        suffix: '-portable.zip',
        label: 'Portable',
        badge: 'x64',
        color: '67b7d1',
        logo: 'windows',
      ),
      (
        os: 'windows',
        arch: 'arm64',
        suffix: '-portable.zip',
        label: 'Portable',
        badge: 'ARM64',
        color: '67b7d1',
        logo: 'windows',
      ),
      (
        os: 'linux',
        arch: 'amd64',
        suffix: '.AppImage',
        label: 'AppImage',
        badge: 'x64',
        color: 'f84e29',
        logo: 'linux',
      ),
      (
        os: 'linux',
        arch: 'amd64',
        suffix: '.deb',
        label: 'DebPackage',
        badge: 'x64',
        color: 'FF9966',
        logo: 'debian',
      ),
      (
        os: 'linux',
        arch: 'amd64',
        suffix: '.rpm',
        label: 'RpmPackage',
        badge: 'x64',
        color: 'F1B42F',
        logo: 'redhat',
      ),
      (
        os: 'linux',
        arch: 'arm64',
        suffix: '.AppImage',
        label: 'AppImage',
        badge: 'ARM64',
        color: 'f84e29',
        logo: 'linux',
      ),
      (
        os: 'linux',
        arch: 'arm64',
        suffix: '.deb',
        label: 'DebPackage',
        badge: 'ARM64',
        color: 'FF9966',
        logo: 'debian',
      ),
      (
        os: 'linux',
        arch: 'arm64',
        suffix: '.rpm',
        label: 'RpmPackage',
        badge: 'ARM64',
        color: 'F1B42F',
        logo: 'redhat',
      ),
    ];

const Map<String, String> _osTitles = <String, String>{
  'android': 'Android',
  'windows': 'Windows',
  'linux': 'Linux',
};

/// 生成与 1.1.3 一致的 Release 页面：changelog 标记块 + 按系统下载表 + 校验说明。
///
/// App 端只展示 `<!-- hanphone:changelog:begin/end -->` 之间的内容，
/// 下载表与校验和信息留给 Release 页面本身。
String _releasePage({
  required List<_Artifact> artifacts,
  required String version,
  required String tag,
  required String repo,
  required String changelog,
}) {
  final names = <String>{for (final artifact in artifacts) artifact.name};
  String url(String name) =>
      'https://github.com/$repo/releases/download/$tag/$name';

  final normalized = changelog.trim();
  final begin = '<!-- hanphone:changelog:begin -->';
  final end = '<!-- hanphone:changelog:end -->';
  final start = normalized.indexOf(begin);
  final stop = normalized.indexOf(end);
  final body = (start >= 0 && stop > start)
      ? normalized.substring(start + begin.length, stop).trim()
      : normalized;

  final rows = StringBuffer();
  for (final os in _osTitles.keys) {
    final buttons = <String>[];
    for (final button in _releaseButtons) {
      if (button.os != os) continue;
      final name =
          'hanphone-blog_${version}_${button.os}-${button.arch}${button.suffix}';
      if (!names.contains(name)) continue;
      buttons.add(
        '                <a href="${url(name)}">'
        '<img src="https://img.shields.io/badge/${button.label}-'
        '${button.badge}-${button.color}.svg?logo=${button.logo}"></a>',
      );
    }
    if (buttons.isEmpty) continue;
    rows
      ..writeln('        <tr>')
      ..writeln('        <td>${_osTitles[os]}</td>')
      ..writeln('            <td>')
      ..writeln(buttons.join('<br>\n'))
      ..writeln('            </td>')
      ..writeln('        </tr>');
  }

  final sums = 'SHA256SUMS-$version.txt';
  return '''$begin
$body
$end

**按系统下载：**

<div align="left">
<table>
    <thead align="left">
        <tr>
            <th>系统</th>
            <th>下载</th>
        </tr>
    </thead>
    <tbody align="left">
$rows    </tbody>
</table>
</div>

**校验与说明**

- 校验和：[$sums](${url(sums)})，清单：[manifest.json](${url('manifest.json')})
- Android 包使用正式签名证书（不再复用 debug 证书）；`armv8` 即 `arm64-v8a`，绝大多数手机选它，老设备选 `armv7`，模拟器 / x86 设备选 `amd64`。
- **从 1.2.0 起签名变更：已经安装 1.1.x 的设备需要先卸载再安装，直接覆盖会报「签名冲突」。**
- Linux AppImage 在无 FUSE 的环境可加 `APPIMAGE_EXTRACT_AND_RUN=1` 运行。
- 桌面 arm64 包由 ARM runner 构建，尚未在真机验证，遇到问题请反馈。
''';
}

void _requireReleaseAssets(List<String> names, String version) {
  final missing = <String>[
    for (final required in _releaseAssets)
      if (!names.contains(
        'hanphone-blog_${version}_${required.os}-${required.arch}'
        '${required.suffix}',
      ))
        'hanphone-blog_${version}_${required.os}-${required.arch}'
            '${required.suffix}',
  ];
  if (missing.isNotEmpty) {
    _fail('发布清单缺少必需资产：\n  ${missing.join('\n  ')}');
  }
}

void _checkManifest(File file, _Options options) {
  if (!file.existsSync()) _fail('找不到清单：${file.path}');
  final raw = jsonDecode(file.readAsStringSync());
  if (raw is! Map<String, Object?>) _fail('${file.path} 不是 JSON 对象');
  final version = raw['version'];
  final tag = raw['tag'];
  if (version is! String) _fail('清单缺少 version');
  if (tag is! String) _fail('清单缺少 tag');
  if (options.tag != null && options.tag != tag) {
    _fail('清单 tag 是 $tag，与期望的 ${options.tag} 不一致');
  }
  if (options.version != null && options.version != version) {
    _fail('清单版本是 $version，与期望的 ${options.version} 不一致');
  }
  final artifacts = raw['artifacts'];
  if (artifacts is! List) _fail('清单缺少 artifacts');
  final names = <String>[
    for (final item in artifacts)
      if (item is Map<String, Object?> && item['name'] is String)
        item['name']! as String,
  ];
  if (options.requireRelease) _requireReleaseAssets(names, version);
  stdout.writeln('✓ manifest $version / $tag：${names.length} 个资产，必需平台齐全');
}

String _versionFromPubspec() {
  final file = File('pubspec.yaml');
  if (!file.existsSync()) _fail('找不到 pubspec.yaml，请在 flutter/ 目录运行');
  final match = RegExp(
    r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)',
    multiLine: true,
  ).firstMatch(file.readAsStringSync());
  if (match == null) _fail('pubspec.yaml 里没有版本号');
  return match.group(1)!;
}

String _gitCommit() {
  try {
    final result = Process.runSync('git', <String>['rev-parse', 'HEAD']);
    if (result.exitCode != 0) return '';
    return (result.stdout as String).trim();
  } on ProcessException {
    return '';
  }
}

Future<String> _sha256(File file) async {
  final digest = await sha256.bind(file.openRead()).first;
  return digest.toString();
}

String _normalizeArch(String arch) => switch (arch) {
  'x64' || 'x86_64' => 'amd64',
  'aarch64' => 'arm64',
  _ => arch,
};

String _humanSize(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(0)} KB';
}

Never _fail(String message) {
  stderr.writeln('release_manifest: $message');
  exit(1);
}
