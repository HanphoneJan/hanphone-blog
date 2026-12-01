import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/model/admin_stats.dart';
import '../../../data/model/admin_visitor.dart';
import '../../../data/repo/admin_repository.dart';

final NotifierProvider<AdminDashboardController, AdminDashboardState>
adminDashboardProvider =
    NotifierProvider<AdminDashboardController, AdminDashboardState>(
      AdminDashboardController.new,
    );

class AdminDashboardState {
  const AdminDashboardState({
    this.stats = const AdminStats(),
    this.monthly = const <AdminMonthly>[],
    this.tags = const <TagBlogCount>[],
    this.types = const <AdminTypeStat>[],
    this.areas = const <AdminVisitorArea>[],
    this.metric = 'views',
    this.areaLevel = 'country',
    this.loading = true,
    this.error,
  });

  final AdminStats stats;
  final List<AdminMonthly> monthly;
  final List<TagBlogCount> tags;
  final List<AdminTypeStat> types;
  final List<AdminVisitorArea> areas;
  final String metric;
  final String areaLevel;
  final bool loading;
  final String? error;

  AdminDashboardState copyWith({
    AdminStats? stats,
    List<AdminMonthly>? monthly,
    List<TagBlogCount>? tags,
    List<AdminTypeStat>? types,
    List<AdminVisitorArea>? areas,
    String? metric,
    String? areaLevel,
    bool? loading,
    String? error,
    bool clearError = false,
  }) {
    return AdminDashboardState(
      stats: stats ?? this.stats,
      monthly: monthly ?? this.monthly,
      tags: tags ?? this.tags,
      types: types ?? this.types,
      areas: areas ?? this.areas,
      metric: metric ?? this.metric,
      areaLevel: areaLevel ?? this.areaLevel,
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class AdminDashboardController extends Notifier<AdminDashboardState> {
  int _monthlySeq = 0;

  static const Map<String, String> metrics = <String, String>{
    'views': '阅读量',
    'visits': '访问量',
    'blogs': '发表数',
    'comments': '评论数',
    'likes': '点赞数',
  };

  @override
  AdminDashboardState build() {
    Future<void>.microtask(refresh);
    return const AdminDashboardState();
  }

  Future<void> refresh() async {
    state = state.copyWith(loading: true, clearError: true);
    final repo = ref.read(adminRepositoryProvider);
    final results = await Future.wait<Object>(<Future<Object>>[
      repo.stats().catchError((Object _) => const AdminStats()),
      repo.tagsWithCount().catchError((Object _) => const <TagBlogCount>[]),
      repo.typeStats().catchError((Object _) => const <AdminTypeStat>[]),
      repo.visitorAreas().catchError((Object _) => const <AdminVisitorArea>[]),
    ]);
    if (!ref.mounted) return;
    state = state.copyWith(
      stats: results[0] as AdminStats,
      tags: results[1] as List<TagBlogCount>,
      types: results[2] as List<AdminTypeStat>,
      areas: results[3] as List<AdminVisitorArea>,
      loading: false,
    );
    await _loadMonthly();
  }

  void selectMetric(String metric) {
    if (metric == state.metric) return;
    state = state.copyWith(metric: metric, monthly: const <AdminMonthly>[]);
    _loadMonthly();
  }

  void selectAreaLevel(String level) {
    if (level == state.areaLevel) return;
    state = state.copyWith(areaLevel: level);
  }

  Future<void> _loadMonthly() async {
    final seq = ++_monthlySeq;
    final metric = state.metric;
    List<AdminMonthly> points;
    try {
      points = await ref.read(adminRepositoryProvider).monthly(metric);
    } catch (_) {
      points = const <AdminMonthly>[];
    }
    if (!ref.mounted || seq != _monthlySeq || metric != state.metric) return;
    state = state.copyWith(monthly: _fillMonths(points));
  }

  /// 最早数据月 → 本月补成连续月份（缺失月为 0），最多 24 个月。
  List<AdminMonthly> _fillMonths(List<AdminMonthly> points) {
    if (points.isEmpty) return const <AdminMonthly>[];
    final values = <String, int>{
      for (final point in points) point.label: point.value,
    };
    final now = DateTime.now();
    final end = DateTime(now.year, now.month);
    DateTime earliest = end;
    for (final point in points) {
      final parts = point.label.split('-');
      if (parts.length < 2) continue;
      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      if (year == null || month == null) continue;
      final date = DateTime(year, month);
      if (date.isBefore(earliest)) earliest = date;
    }
    final start = earliest.isBefore(DateTime(end.year, end.month - 23))
        ? DateTime(end.year, end.month - 23)
        : earliest;
    final result = <AdminMonthly>[];
    var cursor = start;
    while (!cursor.isAfter(end)) {
      final label =
          '${cursor.year.toString().padLeft(4, '0')}-${cursor.month.toString().padLeft(2, '0')}';
      result.add(AdminMonthly(label: label, value: values[label] ?? 0));
      cursor = DateTime(cursor.year, cursor.month + 1);
    }
    return result;
  }
}
