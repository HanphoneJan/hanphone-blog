import 'package:flutter_test/flutter_test.dart';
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
    ReleaseAsset(name: 'hanphone-blog_1.1.2_linux-x64.deb', url: 'linux-x64'),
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
    expect(_release.assetUrlFor(suffix: '.deb', arch: 'x64'), 'linux-x64');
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
}
