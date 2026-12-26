import 'package:material_ui/material_ui.dart';

/// 全 App 圆角尺度（与 Android `ui/theme/Radius.kt` 同值）：
/// 仅在需要时用大圆角，绝大多数元素收在 4–10dp。
///
/// - xs 4：徽章、标签、日期分隔
/// - sm 6：chips、文件图标底、九宫格缩略图
/// - md 8：按钮、浮层小控件、toast、小窗、缩略图
/// - lg 10：卡片、消息气泡、搜索框/聊天输入框、封面
/// - xl 16：仅表单大卡、弹窗、底部弹层
///
/// 头像、圆形图标按钮继续用圆形（BoxShape.circle）。
abstract final class AppRadius {
  static const double xsValue = 4;
  static const double smValue = 6;
  static const double mdValue = 8;
  static const double lgValue = 10;
  static const double xlValue = 16;

  static const BorderRadius xs = BorderRadius.all(Radius.circular(xsValue));
  static const BorderRadius sm = BorderRadius.all(Radius.circular(smValue));
  static const BorderRadius md = BorderRadius.all(Radius.circular(mdValue));
  static const BorderRadius lg = BorderRadius.all(Radius.circular(lgValue));
  static const BorderRadius xl = BorderRadius.all(Radius.circular(xlValue));

  static const RoundedRectangleBorder xsBorder = RoundedRectangleBorder(
    borderRadius: xs,
  );
  static const RoundedRectangleBorder smBorder = RoundedRectangleBorder(
    borderRadius: sm,
  );
  static const RoundedRectangleBorder mdBorder = RoundedRectangleBorder(
    borderRadius: md,
  );
  static const RoundedRectangleBorder lgBorder = RoundedRectangleBorder(
    borderRadius: lg,
  );
  static const RoundedRectangleBorder xlBorder = RoundedRectangleBorder(
    borderRadius: xl,
  );
}
