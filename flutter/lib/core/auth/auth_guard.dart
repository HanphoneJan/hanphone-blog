import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_controller.dart';
/// 需要登录的操作统一入口：未登录时提示并跳登录页。
bool ensureSignedIn(
  BuildContext context,
  WidgetRef ref, {
  String message = '请先登录',
}) {
  final session = ref.read(authControllerProvider);
  if (session?.user != null) return true;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
  );
  context.push('/login');
  return false;
}
