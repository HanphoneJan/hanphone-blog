import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../data/model/notification.dart';
import '../../data/repo/account_repository.dart';

class NotificationFeed {
  const NotificationFeed({
    this.items = const <NotificationItem>[],
    this.page = 1,
    this.total = 0,
    this.unread = 0,
    this.loadingMore = false,
  });

  final List<NotificationItem> items;
  final int page;
  final int total;
  final int unread;
  final bool loadingMore;

  bool get hasMore => items.length < total;

  NotificationFeed copyWith({
    List<NotificationItem>? items,
    int? page,
    int? total,
    int? unread,
    bool? loadingMore,
  }) {
    return NotificationFeed(
      items: items ?? this.items,
      page: page ?? this.page,
      total: total ?? this.total,
      unread: unread ?? this.unread,
      loadingMore: loadingMore ?? this.loadingMore,
    );
  }
}

final AsyncNotifierProvider<NotificationsController, NotificationFeed>
    notificationsProvider =
    AsyncNotifierProvider<NotificationsController, NotificationFeed>(
  NotificationsController.new,
);

class NotificationsController extends AsyncNotifier<NotificationFeed> {
  @override
  Future<NotificationFeed> build() async {
    final session = ref.watch(authControllerProvider);
    if (session?.user == null) return const NotificationFeed();
    final page = await ref.read(accountRepositoryProvider).notifications();
    return NotificationFeed(
      items: page.items,
      page: page.page,
      total: page.total,
      unread: page.unread,
    );
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() async {
      final page = await ref.read(accountRepositoryProvider).notifications();
      return NotificationFeed(
        items: page.items,
        page: page.page,
        total: page.total,
        unread: page.unread,
      );
    });
    ref.read(unreadCountProvider.notifier).set(state.value?.unread ?? 0);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || current.loadingMore || !current.hasMore) return;
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final page = await ref
          .read(accountRepositoryProvider)
          .notifications(page: current.page + 1);
      state = AsyncData(
        current.copyWith(
          items: <NotificationItem>[...current.items, ...page.items],
          page: page.page,
          total: page.total,
          unread: page.unread,
          loadingMore: false,
        ),
      );
      ref.read(unreadCountProvider.notifier).set(page.unread);
    } catch (_) {
      state = AsyncData(current.copyWith(loadingMore: false));
    }
  }

  Future<void> markRead(NotificationItem item) async {
    final current = state.value;
    if (current == null || item.read) return;
    final items = current.items
        .map((each) => each.id == item.id ? each.copyWith(read: true) : each)
        .toList(growable: false);
    final unread = (current.unread - 1).clamp(0, 1 << 30);
    state = AsyncData(current.copyWith(items: items, unread: unread));
    ref.read(unreadCountProvider.notifier).set(unread);
    try {
      await ref.read(accountRepositoryProvider).markNotificationRead(item.id);
    } catch (_) {
      // 失败回滚到原状态。
      if (ref.mounted) state = AsyncData(current);
      ref.read(unreadCountProvider.notifier).set(current.unread);
    }
  }

  Future<void> markAllRead() async {
    final current = state.value;
    if (current == null || current.unread == 0) return;
    final items = current.items
        .map((item) => item.copyWith(read: true))
        .toList(growable: false);
    state = AsyncData(current.copyWith(items: items, unread: 0));
    ref.read(unreadCountProvider.notifier).set(0);
    try {
      await ref.read(accountRepositoryProvider).markAllNotificationsRead();
    } catch (_) {
      if (ref.mounted) state = AsyncData(current);
      ref.read(unreadCountProvider.notifier).set(current.unread);
    }
  }
}

final NotifierProvider<UnreadCountController, int> unreadCountProvider =
    NotifierProvider<UnreadCountController, int>(UnreadCountController.new);

/// 未读数：桌面没有推送，登录后每 60s 轮询一次。
class UnreadCountController extends Notifier<int> {
  Timer? _timer;

  @override
  int build() {
    final session = ref.watch(authControllerProvider);
    _timer?.cancel();
    if (session?.user == null) return 0;
    Future<void>.microtask(refresh);
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => refresh());
    ref.onDispose(() => _timer?.cancel());
    return 0;
  }

  Future<void> refresh() async {
    try {
      final count = await ref.read(accountRepositoryProvider).unreadCount();
      if (ref.mounted) state = count;
    } catch (_) {
      // 轮询失败保持旧值。
    }
  }

  void set(int value) => state = value;
}
