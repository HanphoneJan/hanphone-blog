import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';

import '../../core/i18n/l10n.dart';
import '../../core/platform/platform_capabilities.dart';
import '../../core/utils/log.dart';

/// 移动端全局音频后台服务（Android 前台服务 / iOS Now Playing）。
MusicAudioHandler? musicAudioHandler;

class MusicAudioHandler extends BaseAudioHandler {
  Future<void> Function()? onPlay;
  Future<void> Function()? onPause;
  Future<void> Function()? onNext;
  Future<void> Function()? onPrevious;
  Future<void> Function(Duration position)? onSeek;

  @override
  Future<void> play() async => onPlay?.call();

  @override
  Future<void> pause() async => onPause?.call();

  @override
  Future<void> skipToNext() async => onNext?.call();

  @override
  Future<void> skipToPrevious() async => onPrevious?.call();

  @override
  Future<void> seek(Duration position) async => onSeek?.call(position);

  @override
  Future<void> stop() async => onPause?.call();
}

/// 只在移动端初始化；桌面没有 audio_service 实现，直接跳过。
Future<void> initMusicAudioService() async {
  if (!PlatformCapabilities.forCurrent().isMobile) return;
  try {
    final session = await AudioSession.instance;
    await session.configure(AudioSessionConfiguration.music());
    musicAudioHandler = await AudioService.init(
      builder: MusicAudioHandler.new,
      config: AudioServiceConfig(
        androidNotificationChannelId: 'cn.hanphone.blog.app.music',
        androidNotificationChannelName: L10n.tr('音乐播放'),
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
        androidNotificationIcon: 'mipmap/ic_launcher',
      ),
    );
  } catch (error, stackTrace) {
    AppLog.w('audio service init failed', error, stackTrace);
  }
}
