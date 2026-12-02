import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/l10n.dart';
import '../../../data/model/admin_visitor.dart';
import '../../../data/repo/admin_repository.dart';

final NotifierProvider<AdminVisitorsController, AdminVisitorsState>
adminVisitorsProvider =
    NotifierProvider<AdminVisitorsController, AdminVisitorsState>(
      AdminVisitorsController.new,
    );

class AdminVisitorsState {
  const AdminVisitorsState({
    this.overview = const AdminVisitorOverview(),
    this.items = const <AdminVisitorIp>[],
    this.keyword = '',
    this.sortBy = 'lastVisitTime',
    this.order = 'desc',
    this.page = 1,
    this.totalPages = 1,
    this.total = 0,
    this.loading = true,
    this.message,
  });

  final AdminVisitorOverview overview;
  final List<AdminVisitorIp> items;
  final String keyword;
  final String sortBy;
  final String order;
  final int page;
  final int totalPages;
  final int total;
  final bool loading;
  final String? message;

  AdminVisitorsState copyWith({
    AdminVisitorOverview? overview,
    List<AdminVisitorIp>? items,
    String? keyword,
    String? sortBy,
    String? order,
    int? page,
    int? totalPages,
    int? total,
    bool? loading,
    String? message,
    bool clearMessage = false,
  }) {
    return AdminVisitorsState(
      overview: overview ?? this.overview,
      items: items ?? this.items,
      keyword: keyword ?? this.keyword,
      sortBy: sortBy ?? this.sortBy,
      order: order ?? this.order,
      page: page ?? this.page,
      totalPages: totalPages ?? this.totalPages,
      total: total ?? this.total,
      loading: loading ?? this.loading,
      message: clearMessage ? null : (message ?? this.message),
    );
  }
}

class AdminVisitorsController extends Notifier<AdminVisitorsState> {
  Timer? _searchTimer;
  int _seq = 0;

  @override
  AdminVisitorsState build() {
    ref.onDispose(() => _searchTimer?.cancel());
    Future<void>.microtask(refresh);
    return const AdminVisitorsState();
  }

  void consumeMessage() => state = state.copyWith(clearMessage: true);

  Future<void> refresh() async {
    state = state.copyWith(loading: true, clearMessage: true);
    final repo = ref.read(adminRepositoryProvider);
    final overviewFuture = repo.visitorOverview().catchError(
      (Object _) => const AdminVisitorOverview(),
    );
    try {
      final overview = await overviewFuture;
      if (!ref.mounted) return;
      state = state.copyWith(overview: overview);
    } catch (_) {
      // 概览失败不阻断列表。
    }
    await _loadPage(state.page);
  }

  void search(String value) {
    state = state.copyWith(keyword: value);
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 350), () {
      _loadPage(1);
    });
  }

  void setSort(String by) {
    if (by == state.sortBy) return;
    state = state.copyWith(sortBy: by);
    _loadPage(1);
  }

  void toggleOrder() {
    state = state.copyWith(order: state.order == 'desc' ? 'asc' : 'desc');
    _loadPage(1);
  }

  void goPage(int page) {
    final safe = page.clamp(1, state.totalPages);
    if (safe == state.page) return;
    _loadPage(safe);
  }

  Future<void> clearAll() async {
    try {
      await ref.read(adminRepositoryProvider).clearVisitors();
      if (!ref.mounted) return;
      state = state.copyWith(message: L10n.tr('访客数据已清理'));
      await refresh();
    } catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(message: error.toString());
    }
  }

  Future<void> _loadPage(int page) async {
    final seq = ++_seq;
    state = state.copyWith(loading: true, page: page, clearMessage: true);
    try {
      final result = await ref
          .read(adminRepositoryProvider)
          .visitorIps(
            keyword: state.keyword,
            sortBy: state.sortBy,
            order: state.order,
            page: page,
          );
      if (!ref.mounted || seq != _seq) return;
      state = state.copyWith(
        items: result.content,
        page: page,
        totalPages: result.totalPages < 1 ? 1 : result.totalPages,
        total: result.totalElements,
        loading: false,
      );
    } catch (error) {
      if (!ref.mounted || seq != _seq) return;
      state = state.copyWith(
        items: const <AdminVisitorIp>[],
        loading: false,
        message: error.toString(),
      );
    }
  }
}
