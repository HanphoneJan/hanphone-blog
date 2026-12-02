import 'translations_en_admin.dart';
import 'translations_en_chat.dart';
import 'translations_en_core.dart';
import 'translations_en_music.dart';
import 'translations_en_reading.dart';
import 'translations_en_social.dart';

/// 英文词表：key 是中文原文。
///
/// 分文件维护，避免多人/多个模块同时改同一张大表；未收录的 key 回退中文。
final Map<String, String> enTranslations = <String, String>{
  ...enCoreTranslations,
  ...enReadingTranslations,
  ...enChatTranslations,
  ...enMusicTranslations,
  ...enSocialTranslations,
  ...enAdminTranslations,
};
