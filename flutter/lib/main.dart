import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/platform/window_state.dart';
import 'features/music/music_audio_handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Linux 需要系统 libmpv；缺失时 music 页面会提示不可用，不影响其它功能。
  try {
    MediaKit.ensureInitialized();
  } catch (_) {}
  await initMusicAudioService();
  await initDesktopWindow();
  runApp(const ProviderScope(child: HanphoneBlogApp()));
}
