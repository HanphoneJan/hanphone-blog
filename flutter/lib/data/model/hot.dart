import '../../core/utils/json.dart';

import '../../core/i18n/l10n.dart';

class HotFeedItem {
  const HotFeedItem({
    this.sourceKey = '',
    this.category = '',
    this.itemKey = '',
    this.title = '',
    this.titleZh,
    this.summaryZh,
    this.url = '',
    this.author,
    this.tags,
    this.score,
    this.rank,
    this.publishedAt,
    this.firstSeenAt,
    this.lastSeenAt,
  });

  final String sourceKey;
  final String category;
  final String itemKey;
  final String title;
  final String? titleZh;
  final String? summaryZh;
  final String url;
  final String? author;
  final String? tags;
  final double? score;
  final int? rank;
  final DateTime? publishedAt;
  final DateTime? firstSeenAt;
  final DateTime? lastSeenAt;

  String get displayTitle =>
      (titleZh != null && titleZh!.isNotEmpty) ? titleZh! : title;

  factory HotFeedItem.fromJson(Map<String, dynamic> json) {
    return HotFeedItem(
      sourceKey: asString(json['sourceKey']) ?? '',
      category: asString(json['category']) ?? '',
      itemKey: asString(json['itemKey']) ?? '',
      title: asString(json['title']) ?? '',
      titleZh: asString(json['titleZh']),
      summaryZh: asString(json['summaryZh']),
      url: asString(json['url']) ?? '',
      author: asString(json['author']),
      tags: asString(json['tags']),
      score: json['score'] == null ? null : asDouble(json['score']),
      rank: json['rank'] == null ? null : asInt(json['rank']),
      publishedAt: parseApiDate(json['publishedAt']),
      firstSeenAt: parseApiDate(json['firstSeenAt']),
      lastSeenAt: parseApiDate(json['lastSeenAt']),
    );
  }
}

class HotCategory {
  const HotCategory({this.key = '', this.label = '', this.count = 0});

  final String key;
  final String label;
  final int count;

  factory HotCategory.fromJson(Map<String, dynamic> json) {
    return HotCategory(
      key: asString(json['key']) ?? '',
      label: asString(json['label']) ?? '',
      count: asInt(json['count']),
    );
  }
}

class HotOverview {
  const HotOverview({
    this.updatedAt,
    this.sourceTotal = 0,
    this.sourceHealthy = 0,
    this.itemTotal = 0,
    this.categories = const <HotCategory>[],
    this.topItems = const <HotFeedItem>[],
  });

  final DateTime? updatedAt;
  final int sourceTotal;
  final int sourceHealthy;
  final int itemTotal;
  final List<HotCategory> categories;
  final List<HotFeedItem> topItems;

  factory HotOverview.fromJson(Map<String, dynamic> json) {
    return HotOverview(
      updatedAt: parseApiDate(json['updatedAt']),
      sourceTotal: asInt(json['sourceTotal']),
      sourceHealthy: asInt(json['sourceHealthy']),
      itemTotal: asInt(json['itemTotal']),
      categories: asList(json['categories'], HotCategory.fromJson),
      topItems: asList(json['topItems'], HotFeedItem.fromJson),
    );
  }
}

class BenchmarkMeta {
  const BenchmarkMeta({
    this.key = '',
    this.name = '',
    this.category = '',
    this.unit = '',
    this.higherIsBetter = true,
  });

  final String key;
  final String name;
  final String category;
  final String unit;
  final bool higherIsBetter;

  factory BenchmarkMeta.fromJson(Map<String, dynamic> json) {
    return BenchmarkMeta(
      key: asString(json['key']) ?? '',
      name: asString(json['name']) ?? '',
      category: asString(json['category']) ?? '',
      unit: asString(json['unit']) ?? '',
      higherIsBetter: asBool(json['higherIsBetter'], true),
    );
  }
}

class ModelBenchmarkRow {
  const ModelBenchmarkRow({
    this.modelKey = '',
    this.displayName = '',
    this.vendor,
    this.modality,
    this.openWeights,
    this.releaseDate,
    this.link,
    this.rank,
    this.rankChange,
    this.scores = const <String, double>{},
    this.inputPrice,
    this.outputPrice,
    this.contextWindow,
  });

  final String modelKey;
  final String displayName;
  final String? vendor;
  final String? modality;
  final bool? openWeights;
  final DateTime? releaseDate;
  final String? link;
  final int? rank;
  final int? rankChange;
  final Map<String, double> scores;
  final double? inputPrice;
  final double? outputPrice;
  final int? contextWindow;

  String get vendorLabel => vendor ?? L10n.tr('未知厂商');

  factory ModelBenchmarkRow.fromJson(Map<String, dynamic> json) {
    final rawScores = asMap(json['scores']);
    return ModelBenchmarkRow(
      modelKey: asString(json['modelKey']) ?? '',
      displayName: asString(json['displayName']) ?? '',
      vendor: asString(json['vendor']),
      modality: asString(json['modality']),
      openWeights: json['openWeights'] == null
          ? null
          : asBool(json['openWeights']),
      releaseDate: parseApiDate(json['releaseDate']),
      link: asString(json['link']),
      rank: json['rank'] == null ? null : asInt(json['rank']),
      rankChange: json['rankChange'] == null ? null : asInt(json['rankChange']),
      scores: rawScores.map((key, value) => MapEntry(key, asDouble(value))),
      inputPrice: json['inputPrice'] == null
          ? null
          : asDouble(json['inputPrice']),
      outputPrice: json['outputPrice'] == null
          ? null
          : asDouble(json['outputPrice']),
      contextWindow: json['contextWindow'] == null
          ? null
          : asInt(json['contextWindow']),
    );
  }
}

class ModelLeaderboard {
  const ModelLeaderboard({
    this.modality = '',
    this.label = '',
    this.benchmarks = const <BenchmarkMeta>[],
    this.rows = const <ModelBenchmarkRow>[],
  });

  final String modality;
  final String label;
  final List<BenchmarkMeta> benchmarks;
  final List<ModelBenchmarkRow> rows;

  factory ModelLeaderboard.fromJson(Map<String, dynamic> json) {
    return ModelLeaderboard(
      modality: asString(json['modality']) ?? '',
      label: asString(json['label']) ?? '',
      benchmarks: asList(json['benchmarks'], BenchmarkMeta.fromJson),
      rows: asList(json['rows'], ModelBenchmarkRow.fromJson),
    );
  }
}

class ModelCompare {
  const ModelCompare({
    this.models = const <ModelBenchmarkRow>[],
    this.benchmarks = const <BenchmarkMeta>[],
  });

  final List<ModelBenchmarkRow> models;
  final List<BenchmarkMeta> benchmarks;

  factory ModelCompare.fromJson(Map<String, dynamic> json) {
    return ModelCompare(
      models: asList(json['models'], ModelBenchmarkRow.fromJson),
      benchmarks: asList(json['benchmarks'], BenchmarkMeta.fromJson),
    );
  }
}

class Vendor {
  const Vendor({
    this.key = '',
    this.label = '',
    this.modelCount = 0,
    this.focused = false,
    this.priority = 0,
  });

  final String key;
  final String label;
  final int modelCount;
  final bool focused;
  final int priority;

  factory Vendor.fromJson(Map<String, dynamic> json) {
    return Vendor(
      key: asString(json['key']) ?? '',
      label: asString(json['label']) ?? '',
      modelCount: asInt(json['modelCount']),
      focused: asBool(json['focused']),
      priority: asInt(json['priority']),
    );
  }
}

class TrendPoint {
  const TrendPoint({this.date = '', this.score, this.rank});

  final String date;
  final double? score;
  final int? rank;

  factory TrendPoint.fromJson(Map<String, dynamic> json) {
    return TrendPoint(
      date: asString(json['date']) ?? '',
      score: json['score'] == null ? null : asDouble(json['score']),
      rank: json['rank'] == null ? null : asInt(json['rank']),
    );
  }
}

class TrendSeries {
  const TrendSeries({
    this.key = '',
    this.label = '',
    this.unit,
    this.points = const <TrendPoint>[],
  });

  final String key;
  final String label;
  final String? unit;
  final List<TrendPoint> points;

  factory TrendSeries.fromJson(Map<String, dynamic> json) {
    return TrendSeries(
      key: asString(json['key']) ?? '',
      label: asString(json['label']) ?? '',
      unit: asString(json['unit']),
      points: asList(json['points'], TrendPoint.fromJson),
    );
  }
}

class LeaderboardTrend {
  const LeaderboardTrend({
    this.modality = '',
    this.benchmarkKey,
    this.benchmarkName,
    this.unit,
    this.series = const <TrendSeries>[],
  });

  final String modality;
  final String? benchmarkKey;
  final String? benchmarkName;
  final String? unit;
  final List<TrendSeries> series;

  factory LeaderboardTrend.fromJson(Map<String, dynamic> json) {
    return LeaderboardTrend(
      modality: asString(json['modality']) ?? '',
      benchmarkKey: asString(json['benchmarkKey']),
      benchmarkName: asString(json['benchmarkName']),
      unit: asString(json['unit']),
      series: asList(json['series'], TrendSeries.fromJson),
    );
  }
}

class HotSourceStatus {
  const HotSourceStatus({
    this.sourceKey = '',
    this.category = '',
    this.displayName = '',
    this.sourceUrl = '',
    this.enabled = true,
    this.itemCount,
    this.lastStatus,
    this.lastError,
    this.lastSuccessAt,
  });

  final String sourceKey;
  final String category;
  final String displayName;
  final String sourceUrl;
  final bool enabled;
  final int? itemCount;
  final String? lastStatus;
  final String? lastError;
  final DateTime? lastSuccessAt;

  factory HotSourceStatus.fromJson(Map<String, dynamic> json) {
    return HotSourceStatus(
      sourceKey: asString(json['sourceKey']) ?? '',
      category: asString(json['category']) ?? '',
      displayName: asString(json['displayName']) ?? '',
      sourceUrl: asString(json['sourceUrl']) ?? '',
      enabled: asBool(json['enabled'], true),
      itemCount: json['itemCount'] == null ? null : asInt(json['itemCount']),
      lastStatus: asString(json['lastStatus']),
      lastError: asString(json['lastError']),
      lastSuccessAt: parseApiDate(json['lastSuccessAt']),
    );
  }
}
