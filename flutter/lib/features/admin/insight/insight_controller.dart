import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/l10n.dart';
import '../../../data/model/admin_insight.dart';
import '../../../data/model/hot.dart';
import '../../../data/repo/admin_payloads.dart';
import '../../../data/repo/admin_repository.dart';

final NotifierProvider<AdminInsightController, AdminInsightState>
adminInsightProvider =
    NotifierProvider<AdminInsightController, AdminInsightState>(
      AdminInsightController.new,
    );

class AdminInsightState {
  const AdminInsightState({
    this.running = false,
    this.loading = true,
    this.collecting = false,
    this.sources = const <HotSourceStatus>[],
    this.runs = const <AdminCollectRun>[],
    this.runTotal = 0,
    this.runPages = 1,
    this.runPage = 0,
    this.runsLoading = false,
    this.filterTrigger = '',
    this.filterResult = '',
    this.filterRange = '',
    this.order = 'newest',
    this.runKeyword = '',
    this.summary,
    this.summaryBaseUrl = '',
    this.summaryModel = '',
    this.summaryHeaders = '',
    this.savingSummary = false,
    this.togglingSummary = false,
    this.testingSummary = false,
    this.testResult,
    this.rebuildBusy = false,
    this.rebuildSummary,
    this.message,
  });

  final bool running;
  final bool loading;
  final bool collecting;
  final List<HotSourceStatus> sources;
  final List<AdminCollectRun> runs;
  final int runTotal;
  final int runPages;
  final int runPage;
  final bool runsLoading;
  final String filterTrigger;
  final String filterResult;
  final String filterRange;
  final String order;
  final String runKeyword;
  final AdminSummarySettings? summary;
  final String summaryBaseUrl;
  final String summaryModel;
  final String summaryHeaders;
  final bool savingSummary;
  final bool togglingSummary;
  final bool testingSummary;
  final String? testResult;
  final bool rebuildBusy;
  final AdminRebuildSummary? rebuildSummary;
  final String? message;

  int get healthyCount =>
      sources.where((source) => source.lastStatus == 'SUCCESS').length;

  AdminInsightState copyWith({
    bool? running,
    bool? loading,
    bool? collecting,
    List<HotSourceStatus>? sources,
    List<AdminCollectRun>? runs,
    int? runTotal,
    int? runPages,
    int? runPage,
    bool? runsLoading,
    String? filterTrigger,
    String? filterResult,
    String? filterRange,
    String? order,
    String? runKeyword,
    AdminSummarySettings? summary,
    String? summaryBaseUrl,
    String? summaryModel,
    String? summaryHeaders,
    bool? savingSummary,
    bool? togglingSummary,
    bool? testingSummary,
    String? testResult,
    bool clearTestResult = false,
    bool? rebuildBusy,
    AdminRebuildSummary? rebuildSummary,
    String? message,
    bool clearMessage = false,
  }) {
    return AdminInsightState(
      running: running ?? this.running,
      loading: loading ?? this.loading,
      collecting: collecting ?? this.collecting,
      sources: sources ?? this.sources,
      runs: runs ?? this.runs,
      runTotal: runTotal ?? this.runTotal,
      runPages: runPages ?? this.runPages,
      runPage: runPage ?? this.runPage,
      runsLoading: runsLoading ?? this.runsLoading,
      filterTrigger: filterTrigger ?? this.filterTrigger,
      filterResult: filterResult ?? this.filterResult,
      filterRange: filterRange ?? this.filterRange,
      order: order ?? this.order,
      runKeyword: runKeyword ?? this.runKeyword,
      summary: summary ?? this.summary,
      summaryBaseUrl: summaryBaseUrl ?? this.summaryBaseUrl,
      summaryModel: summaryModel ?? this.summaryModel,
      summaryHeaders: summaryHeaders ?? this.summaryHeaders,
      savingSummary: savingSummary ?? this.savingSummary,
      togglingSummary: togglingSummary ?? this.togglingSummary,
      testingSummary: testingSummary ?? this.testingSummary,
      testResult: clearTestResult ? null : (testResult ?? this.testResult),
      rebuildBusy: rebuildBusy ?? this.rebuildBusy,
      rebuildSummary: rebuildSummary ?? this.rebuildSummary,
      message: clearMessage ? null : (message ?? this.message),
    );
  }
}

class AdminInsightController extends Notifier<AdminInsightState> {
  Timer? _searchTimer;
  int _runsSeq = 0;

  @override
  AdminInsightState build() {
    ref.onDispose(() => _searchTimer?.cancel());
    Future<void>.microtask(loadAll);
    return const AdminInsightState();
  }

  void consumeMessage() => state = state.copyWith(clearMessage: true);

  Future<void> loadAll() async {
    state = state.copyWith(
      loading: true,
      clearMessage: true,
      clearTestResult: true,
    );
    final repo = ref.read(adminRepositoryProvider);
    final results = await Future.wait<Object?>(<Future<Object?>>[
      repo.hotStatus().catchError((Object _) => <String, Object?>{}),
      repo.hotSources().catchError((Object _) => const <HotSourceStatus>[]),
      repo
          .summarySettings()
          .then<AdminSummarySettings?>((value) => value)
          .catchError((Object _) => null),
      repo
          .hotRuns(
            page: state.runPage,
            size: 10,
            triggerType: state.filterTrigger,
            result: state.filterResult,
            keyword: state.runKeyword,
            order: state.order,
            from: _rangeStart(),
          )
          .catchError((Object _) => const AdminCollectRunsPage()),
    ]);
    if (!ref.mounted) return;
    final status = results[0] as Map<String, Object?>;
    final summary = results[2] as AdminSummarySettings?;
    final runs = results[3] as AdminCollectRunsPage;
    state = state.copyWith(
      running: status['running'] == true,
      sources: results[1] as List<HotSourceStatus>,
      summary: summary,
      summaryBaseUrl: summary?.baseUrl ?? state.summaryBaseUrl,
      summaryModel: summary?.model ?? state.summaryModel,
      summaryHeaders: summary?.headers ?? state.summaryHeaders,
      runs: runs.content,
      runTotal: runs.totalElements,
      runPages: runs.totalPages < 1 ? 1 : runs.totalPages,
      loading: false,
    );
  }

  Future<void> collect() async {
    if (state.collecting) return;
    state = state.copyWith(collecting: true, clearMessage: true);
    try {
      final result = await ref.read(adminRepositoryProvider).collectHot();
      if (!ref.mounted) return;
      state = state.copyWith(
        running: true,
        message: result['started'] == true
            ? L10n.tr('采集已开始')
            : L10n.tr('采集正在进行中'),
      );
      var finished = false;
      for (var i = 0; i < 60; i++) {
        await Future<void>.delayed(const Duration(seconds: 3));
        final status = await ref
            .read(adminRepositoryProvider)
            .hotStatus()
            .catchError((Object _) => <String, Object?>{});
        if (!ref.mounted) return;
        final running = status['running'] == true;
        state = state.copyWith(running: running);
        if (!running) {
          finished = true;
          break;
        }
      }
      final sources = await ref
          .read(adminRepositoryProvider)
          .hotSources()
          .catchError((Object _) => state.sources);
      if (!ref.mounted) return;
      state = state.copyWith(
        sources: sources,
        message: finished ? L10n.tr('采集完成') : L10n.tr('采集仍在后台进行，可稍后刷新'),
      );
      await loadRuns();
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
    } finally {
      if (ref.mounted) state = state.copyWith(collecting: false);
    }
  }

  void setTrigger(String value) {
    if (value == state.filterTrigger) return;
    state = state.copyWith(filterTrigger: value, runPage: 0);
    loadRuns();
  }

  void setResult(String value) {
    if (value == state.filterResult) return;
    state = state.copyWith(filterResult: value, runPage: 0);
    loadRuns();
  }

  void setRange(String value) {
    if (value == state.filterRange) return;
    state = state.copyWith(filterRange: value, runPage: 0);
    loadRuns();
  }

  void updateOrder(String value) {
    if (value == state.order) return;
    state = state.copyWith(order: value, runPage: 0);
    loadRuns();
  }

  void searchRuns(String value) {
    state = state.copyWith(runKeyword: value);
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 350), () {
      state = state.copyWith(runPage: 0);
      loadRuns();
    });
  }

  void resetRunFilters() {
    state = state.copyWith(
      filterTrigger: '',
      filterResult: '',
      filterRange: '',
      order: 'newest',
      runKeyword: '',
      runPage: 0,
    );
    loadRuns();
  }

  void goRunPage(int page) {
    final safe = page.clamp(0, state.runPages - 1);
    if (safe == state.runPage) return;
    state = state.copyWith(runPage: safe);
    loadRuns();
  }

  Future<void> loadRuns() async {
    if (!ref.mounted) return;
    final seq = ++_runsSeq;
    state = state.copyWith(runsLoading: true);
    try {
      final page = await ref
          .read(adminRepositoryProvider)
          .hotRuns(
            page: state.runPage,
            size: 10,
            triggerType: state.filterTrigger,
            result: state.filterResult,
            keyword: state.runKeyword,
            order: state.order,
            from: _rangeStart(),
          );
      if (!ref.mounted || seq != _runsSeq) return;
      state = state.copyWith(
        runs: page.content,
        runTotal: page.totalElements,
        runPages: page.totalPages < 1 ? 1 : page.totalPages,
        runsLoading: false,
      );
    } catch (error) {
      if (!ref.mounted || seq != _runsSeq) return;
      state = state.copyWith(runsLoading: false, message: error.toString());
    }
  }

  String? _rangeStart() {
    final now = DateTime.now();
    return switch (state.filterRange) {
      '7' => _date(now.subtract(const Duration(days: 6))),
      '30' => _date(now.subtract(const Duration(days: 29))),
      _ => null,
    };
  }

  String _date(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  void updateSummaryBaseUrl(String value) =>
      state = state.copyWith(summaryBaseUrl: value);
  void updateSummaryModel(String value) =>
      state = state.copyWith(summaryModel: value);
  void updateSummaryHeaders(String value) =>
      state = state.copyWith(summaryHeaders: value);

  Future<void> saveSummary(String apiKey) async {
    state = state.copyWith(savingSummary: true, clearMessage: true);
    try {
      final settings = await ref
          .read(adminRepositoryProvider)
          .saveSummarySettings(
            summarySettingsPayload(
              baseUrl: state.summaryBaseUrl,
              model: state.summaryModel,
              headers: state.summaryHeaders,
              apiKey: apiKey,
            ),
          );
      if (!ref.mounted) return;
      state = state.copyWith(
        summary: settings,
        summaryBaseUrl: settings.baseUrl ?? state.summaryBaseUrl,
        summaryModel: settings.model ?? state.summaryModel,
        summaryHeaders: settings.headers ?? state.summaryHeaders,
        message: L10n.tr('摘要配置已保存'),
      );
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
    } finally {
      if (ref.mounted) state = state.copyWith(savingSummary: false);
    }
  }

  Future<void> toggleSummary() async {
    final current = state.summary;
    if (current == null) return;
    state = state.copyWith(togglingSummary: true);
    try {
      final next = !current.toggleEnabled;
      final settings = await ref
          .read(adminRepositoryProvider)
          .saveSummarySettings(
            summarySettingsPayload(
              baseUrl: state.summaryBaseUrl,
              model: state.summaryModel,
              headers: state.summaryHeaders,
              enabled: next,
            ),
          );
      if (!ref.mounted) return;
      state = state.copyWith(
        summary: settings,
        message: next ? L10n.tr('AI 摘要已启用') : L10n.tr('AI 摘要已暂停'),
      );
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
    } finally {
      if (ref.mounted) state = state.copyWith(togglingSummary: false);
    }
  }

  Future<void> testSummary() async {
    state = state.copyWith(testingSummary: true, clearTestResult: true);
    try {
      final result = await ref.read(adminRepositoryProvider).testSummary();
      if (ref.mounted) {
        state = state.copyWith(
          testResult: L10n.tr('成功：{message}', {'message': result}),
        );
      }
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(
          testResult: L10n.tr('失败：{message}', {'message': error}),
        );
      }
    } finally {
      if (ref.mounted) state = state.copyWith(testingSummary: false);
    }
  }

  Future<void> rebuild(bool dryRun) async {
    if (state.rebuildBusy) return;
    state = state.copyWith(rebuildBusy: true, clearMessage: true);
    try {
      final summary = await ref
          .read(adminRepositoryProvider)
          .rebuildNormalization(dryRun);
      if (!ref.mounted) return;
      state = state.copyWith(
        rebuildSummary: summary,
        message: dryRun ? L10n.tr('预演完成') : L10n.tr('模型归一重建完成'),
      );
      if (!dryRun) {
        final sources = await ref
            .read(adminRepositoryProvider)
            .hotSources()
            .catchError((Object _) => state.sources);
        if (ref.mounted) state = state.copyWith(sources: sources);
        await loadRuns();
      }
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
    } finally {
      if (ref.mounted) state = state.copyWith(rebuildBusy: false);
    }
  }
}
