import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

class AdminPage<T> {
  const AdminPage({required this.items, this.page = 1, this.totalPages = 1});

  final List<T> items;
  final int page;
  final int totalPages;
}

class AdminListState<T> {
  const AdminListState({
    this.items = const <Never>[],
    this.page = 1,
    this.totalPages = 1,
    this.loading = true,
    this.loadingMore = false,
    this.keyword = '',
    this.error,
  });

  final List<T> items;
  final int page;
  final int totalPages;
  final bool loading;
  final bool loadingMore;
  final String keyword;
  final String? error;

  bool get hasMore => page < totalPages;

  AdminListState<T> copyWith({
    List<T>? items,
    int? page,
    int? totalPages,
    bool? loading,
    bool? loadingMore,
    String? keyword,
    String? error,
    bool clearError = false,
  }) {
    return AdminListState<T>(
      items: items ?? this.items,
      page: page ?? this.page,
      totalPages: totalPages ?? this.totalPages,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      keyword: keyword ?? this.keyword,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// 后台列表公共逻辑：首载、下拉刷新、加载更多、搜索防抖。
abstract class AdminListController<T> extends Notifier<AdminListState<T>> {
  int get pageSize => 10;

  /// 一次性列表传 false。
  bool get paged => true;

  /// 输入是否触发重新请求；false 时只更新 keyword，由页面本地过滤。
  bool get remoteSearch => false;

  Future<AdminPage<T>> fetchPage(int page, String keyword);

  Timer? _searchTimer;

  @override
  AdminListState<T> build() {
    ref.onDispose(() => _searchTimer?.cancel());
    Future<void>.microtask(() => load(reset: true));
    return AdminListState<T>();
  }

  Future<void> refresh() => load(reset: true);

  Future<void> loadMore() async {
    final current = state;
    if (!paged || current.loading || current.loadingMore || !current.hasMore) {
      return;
    }
    await load(reset: false);
  }

  void search(String value) {
    state = state.copyWith(keyword: value);
    if (!remoteSearch) return;
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 350), () {
      load(reset: true);
    });
  }

  Future<void> load({required bool reset}) async {
    final current = state;
    if (!reset && (!paged || current.loading || current.loadingMore)) return;
    state = current.copyWith(
      loading: reset,
      loadingMore: !reset,
      clearError: true,
    );
    final target = reset ? 1 : current.page + 1;
    try {
      final page = await fetchPage(target, current.keyword.trim());
      if (!ref.mounted) return;
      state = AdminListState<T>(
        items: reset ? page.items : <T>[...current.items, ...page.items],
        page: page.page,
        totalPages: paged
            ? (page.totalPages < page.page ? page.page : page.totalPages)
            : 1,
        loading: false,
        loadingMore: false,
        keyword: current.keyword,
      );
    } catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        loading: false,
        loadingMore: false,
        error: error.toString(),
      );
    }
  }

  void setItems(List<T> items) {
    state = state.copyWith(items: items);
  }

  void removeWhere(bool Function(T item) test) {
    state = state.copyWith(
      items: state.items.where((item) => !test(item)).toList(growable: false),
    );
  }
}
