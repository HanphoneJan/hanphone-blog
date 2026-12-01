import '../../core/utils/json.dart';

class AdminCollectRun {
  const AdminCollectRun({
    this.id = 0,
    this.triggerType = '',
    this.startedAt,
    this.finishedAt,
    this.totalSources = 0,
    this.successCount = 0,
    this.failedCount = 0,
    this.detail,
  });

  final int id;
  final String triggerType;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final int totalSources;
  final int successCount;
  final int failedCount;
  final String? detail;

  factory AdminCollectRun.fromJson(Map<String, dynamic> json) {
    return AdminCollectRun(
      id: asInt(json['id']),
      triggerType: asString(json['triggerType']) ?? '',
      startedAt: parseApiDate(json['startedAt']),
      finishedAt: parseApiDate(json['finishedAt']),
      totalSources: asInt(json['totalSources']),
      successCount: asInt(json['successCount']),
      failedCount: asInt(json['failedCount']),
      detail: asString(json['detail']),
    );
  }
}

class AdminCollectRunsPage {
  const AdminCollectRunsPage({
    this.content = const <AdminCollectRun>[],
    this.page = 0,
    this.size = 0,
    this.totalElements = 0,
    this.totalPages = 0,
  });

  final List<AdminCollectRun> content;
  final int page;
  final int size;
  final int totalElements;
  final int totalPages;

  factory AdminCollectRunsPage.fromJson(Map<String, dynamic> json) {
    return AdminCollectRunsPage(
      content: asList(json['content'], AdminCollectRun.fromJson),
      page: asInt(json['page']),
      size: asInt(json['size']),
      totalElements: asInt(json['totalElements']),
      totalPages: asInt(json['totalPages']),
    );
  }
}

class AdminSummarySettings {
  const AdminSummarySettings({
    this.baseUrl,
    this.model,
    this.headers,
    this.enabled = false,
    this.configured = false,
    this.toggleEnabled = true,
    this.hasApiKey = false,
  });

  final String? baseUrl;
  final String? model;
  final String? headers;
  final bool enabled;
  final bool configured;
  final bool toggleEnabled;
  final bool hasApiKey;

  factory AdminSummarySettings.fromJson(Map<String, dynamic> json) {
    return AdminSummarySettings(
      baseUrl: asString(json['baseUrl']),
      model: asString(json['model']),
      headers: asString(json['headers']),
      enabled: asBool(json['enabled']),
      configured: asBool(json['configured']),
      toggleEnabled: asBool(json['toggleEnabled'], true),
      hasApiKey: asBool(json['hasApiKey']),
    );
  }
}

class AdminRebuildChange {
  const AdminRebuildChange({
    this.newKey = '',
    this.keptFrom = '',
    this.keptName = '',
    this.removed = const <String>[],
  });

  final String newKey;
  final String keptFrom;
  final String keptName;
  final List<String> removed;

  factory AdminRebuildChange.fromJson(Map<String, dynamic> json) {
    return AdminRebuildChange(
      newKey: asString(json['newKey']) ?? '',
      keptFrom: asString(json['keptFrom']) ?? '',
      keptName: asString(json['keptName']) ?? '',
      removed: (json['removed'] is List)
          ? (json['removed'] as List)
                .map((item) => asString(item) ?? '')
                .where((item) => item.isNotEmpty)
                .toList(growable: false)
          : const <String>[],
    );
  }
}

class AdminRebuildSummary {
  const AdminRebuildSummary({
    this.dryRun = false,
    this.totalEntities = 0,
    this.groupsMerged = 0,
    this.entitiesRemoved = 0,
    this.keysChanged = 0,
    this.changes = const <AdminRebuildChange>[],
  });

  final bool dryRun;
  final int totalEntities;
  final int groupsMerged;
  final int entitiesRemoved;
  final int keysChanged;
  final List<AdminRebuildChange> changes;

  factory AdminRebuildSummary.fromJson(Map<String, dynamic> json) {
    return AdminRebuildSummary(
      dryRun: asBool(json['dryRun']),
      totalEntities: asInt(json['totalEntities']),
      groupsMerged: asInt(json['groupsMerged']),
      entitiesRemoved: asInt(json['entitiesRemoved']),
      keysChanged: asInt(json['keysChanged']),
      changes: asList(json['changes'], AdminRebuildChange.fromJson),
    );
  }
}
