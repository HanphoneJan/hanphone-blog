import 'dart:io';

/// 平台能力判定。页面只读这些布尔值，不直接 `Platform.isLinux`。
enum HostPlatform { linux, windows, macOS, android, iOS, unknown }

HostPlatform detectHostPlatform() {
  if (Platform.isLinux) return HostPlatform.linux;
  if (Platform.isWindows) return HostPlatform.windows;
  if (Platform.isMacOS) return HostPlatform.macOS;
  if (Platform.isAndroid) return HostPlatform.android;
  if (Platform.isIOS) return HostPlatform.iOS;
  return HostPlatform.unknown;
}

class PlatformCapabilities {
  const PlatformCapabilities({
    required this.platform,
    required this.embeddedWebView,
    required this.pushNotifications,
    required this.backgroundAudio,
  });

  factory PlatformCapabilities.forCurrent() {
    final platform = detectHostPlatform();
    final mobile = platform == HostPlatform.android ||
        platform == HostPlatform.iOS;
    return PlatformCapabilities(
      platform: platform,
      // Linux 无官方 WebView；Windows 需要社区插件（M4 再定）。
      embeddedWebView: mobile || platform == HostPlatform.macOS,
      pushNotifications: mobile,
      backgroundAudio: mobile,
    );
  }

  final HostPlatform platform;
  final bool embeddedWebView;
  final bool pushNotifications;
  final bool backgroundAudio;

  bool get isMobile =>
      platform == HostPlatform.android || platform == HostPlatform.iOS;

  bool get isDesktop =>
      platform == HostPlatform.linux ||
      platform == HostPlatform.windows ||
      platform == HostPlatform.macOS;
}
