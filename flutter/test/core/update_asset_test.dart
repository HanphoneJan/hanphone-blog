import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/platform/platform_capabilities.dart';
import 'package:hanphone_blog/core/update/update_service.dart';

const _release = AppRelease(
  version: '1.1.2',
  tag: 'app-v1.1.2',
  assets: <ReleaseAsset>[
    ReleaseAsset(
      name: 'hanphone-blog_1.1.2_android-arm64.apk',
      url: 'android-arm64',
    ),
    ReleaseAsset(
      name: 'hanphone-blog_1.1.2_android-armv7.apk',
      url: 'android-armv7',
    ),
    ReleaseAsset(
      name: 'hanphone-blog_1.1.2_android-amd64.apk',
      url: 'android-amd64',
    ),
    ReleaseAsset(
      name: 'hanphone-blog_1.1.2_android-universal.apk',
      url: 'android-universal',
    ),
    ReleaseAsset(name: 'hanphone-blog_1.1.2_amd64.deb', url: 'linux-amd64'),
    ReleaseAsset(
      name: 'hanphone-blog_1.1.2_linux-arm64.deb',
      url: 'linux-arm64',
    ),
    ReleaseAsset(
      name: 'hanphone-blog_1.1.2_windows-x64.zip',
      url: 'windows-x64',
    ),
    ReleaseAsset(
      name: 'hanphone-blog_1.1.2_windows-arm64.zip',
      url: 'windows-arm64',
    ),
  ],
);

const _canonical = AppRelease(
  version: '1.1.3',
  tag: 'app-v1.1.3',
  assets: <ReleaseAsset>[
    ReleaseAsset(
      name: 'hanphone-blog_1.1.3_android-amd64.apk',
      url: 'android-amd64',
    ),
    ReleaseAsset(
      name: 'hanphone-blog_1.1.3_android-arm64.apk',
      url: 'android-arm64',
    ),
    ReleaseAsset(
      name: 'hanphone-blog_1.1.3_linux-amd64.deb',
      url: 'linux-amd64',
    ),
    ReleaseAsset(
      name: 'hanphone-blog_1.1.3_windows-amd64-setup.exe',
      url: 'windows-amd64-setup',
    ),
    ReleaseAsset(
      name: 'hanphone-blog_1.1.3_windows-amd64-portable.zip',
      url: 'windows-amd64-portable',
    ),
  ],
);

void main() {
  test('Android 按 ABI 选择 APK', () {
    expect(
      _release.assetUrlFor(suffix: '.apk', arch: 'arm64'),
      'android-arm64',
    );
    expect(_release.assetUrlFor(suffix: '.apk', arch: 'arm'), 'android-armv7');
    expect(_release.assetUrlFor(suffix: '.apk', arch: 'x64'), 'android-amd64');
    expect(
      _release.assetUrlFor(suffix: '.apk', arch: 'ia32'),
      'android-universal',
    );
  });

  test('桌面端按 ABI 选择安装包', () {
    expect(_release.assetUrlFor(suffix: '.deb', arch: 'x64'), 'linux-amd64');
    expect(_release.assetUrlFor(suffix: '.deb', arch: 'arm64'), 'linux-arm64');
    expect(_release.assetUrlFor(suffix: '.zip', arch: 'x64'), 'windows-x64');
    expect(
      _release.assetUrlFor(suffix: '.zip', arch: 'arm64'),
      'windows-arm64',
    );
  });

  test('没有架构资产时回退第一个匹配项', () {
    expect(_release.assetUrlFor(suffix: '.apk'), 'android-arm64');
    expect(_release.assetUrlFor(suffix: '.dmg'), isNull);
  });

  test('有架构标签但都不匹配时拒绝回退到别的架构', () {
    const onlyAmd64 = AppRelease(
      version: '1.1.3',
      tag: 'app-v1.1.3',
      assets: <ReleaseAsset>[
        ReleaseAsset(
          name: 'hanphone-blog_1.1.3_android-amd64.apk',
          url: 'android-amd64',
        ),
      ],
    );
    expect(onlyAmd64.assetUrlFor(suffix: '.apk', arch: 'arm64'), isNull);
  });

  test('规范资产名优先于旧命名的模糊匹配', () {
    expect(
      _canonical.urlFor(
        const UpdateTarget(
          os: 'windows',
          arch: 'amd64',
          extension: 'exe',
          form: 'setup',
        ),
      ),
      'windows-amd64-setup',
    );
    expect(
      _canonical.urlFor(
        const UpdateTarget(os: 'linux', arch: 'amd64', extension: 'deb'),
      ),
      'linux-amd64',
    );
  });

  test('拿不到资产列表时按规范名拼下载地址', () {
    const fromAtom = AppRelease(version: '1.1.3', tag: 'app-v1.1.3');
    expect(
      fromAtom.urlFor(
        const UpdateTarget(os: 'android', arch: 'arm64', extension: 'apk'),
      ),
      'https://github.com/HanphoneJan/hanphone-blog/releases/download/app-v1.1.3/'
      'hanphone-blog_1.1.3_android-arm64.apk',
    );
  });

  test('平台 + ABI 映射到正确的目标格式', () {
    expect(
      updateTargetFor(HostPlatform.android, 'arm')?.canonicalName('1.1.3'),
      'hanphone-blog_1.1.3_android-armv7.apk',
    );
    expect(
      updateTargetFor(HostPlatform.android, 'arm64')?.canonicalName('1.1.3'),
      'hanphone-blog_1.1.3_android-armv8.apk',
    );
    expect(
      updateTargetFor(HostPlatform.windows, 'x64')?.canonicalName('1.1.3'),
      'hanphone-blog_1.1.3_windows-amd64-setup.exe',
    );
    expect(
      updateTargetFor(HostPlatform.linux, 'arm64')?.canonicalName('1.1.3'),
      'hanphone-blog_1.1.3_linux-arm64.deb',
    );
    expect(updateTargetFor(HostPlatform.iOS, 'arm64'), isNull);
  });

  test('armv8 目标能选中新版 armv8 资产，也能兼容旧版 arm64 资产', () {
    const newRelease = AppRelease(
      version: '1.1.3',
      tag: 'app-v1.1.3',
      assets: <ReleaseAsset>[
        ReleaseAsset(
          name: 'hanphone-blog_1.1.3_android-amd64.apk',
          url: 'android-amd64',
        ),
        ReleaseAsset(
          name: 'hanphone-blog_1.1.3_android-armv8.apk',
          url: 'android-armv8',
        ),
      ],
    );
    const oldRelease = AppRelease(
      version: '1.1.2',
      tag: 'app-v1.1.2',
      assets: <ReleaseAsset>[
        ReleaseAsset(
          name: 'hanphone-blog_1.1.2_android-arm64.apk',
          url: 'android-arm64',
        ),
      ],
    );
    const target = UpdateTarget(os: 'android', arch: 'armv8', extension: 'apk');
    expect(newRelease.urlFor(target), 'android-armv8');
    expect(oldRelease.urlFor(target), 'android-arm64');
  });

  test('releaseChangelog 只取标记块，回退整段正文', () {
    const body = '''
<!-- hanphone:changelog:begin -->
### 新增
- 测试
<!-- hanphone:changelog:end -->

**按系统下载**
<table></table>
''';
    expect(releaseChangelog(body), '### 新增\n- 测试');
    expect(releaseChangelog('  纯文本说明  '), '纯文本说明');
  });

  test('atom 兜底只取 app-v* tag', () {
    const feed = '''
<feed>
  <entry>
    <link rel="alternate" type="text/html"
      href="https://github.com/HanphoneJan/hanphone-blog/releases/tag/v1.4.5"/>
  </entry>
  <entry>
    <link rel="alternate" type="text/html"
      href="https://github.com/HanphoneJan/hanphone-blog/releases/tag/app-v1.1.2"/>
  </entry>
</feed>
''';
    expect(releaseTagsFromAtom(feed), <String>{'app-v1.1.2'});
  });
}
