import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/l10n.dart';
import 'auth_controller.dart';

/// 需要登录的操作统一入口：未登录时提示并跳登录页。
bool ensureSignedIn(BuildContext context, WidgetRef ref, {String? message}) {
  final session = ref.read(authControllerProvider);
  if (session?.user != null) return true;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message ?? context.tr('请先登录')),
      duration: const Duration(seconds: 2),
    ),
  );
  context.push('/login');
  return false;
}
