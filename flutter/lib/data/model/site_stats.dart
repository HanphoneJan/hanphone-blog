import '../../core/utils/json.dart';

class SiteStats {
  const SiteStats({
    this.blogCount = 0,
    this.essayCount = 0,
    this.projectCount = 0,
    this.messageCount = 0,
    this.docCount = 0,
  });

  final int blogCount;
  final int essayCount;
  final int projectCount;
  final int messageCount;
  final int docCount;

  factory SiteStats.fromJson(Map<String, dynamic> json) {
    return SiteStats(
      blogCount: asInt(json['blogCount']),
      essayCount: asInt(json['essayCount']),
      projectCount: asInt(json['projectCount']),
      messageCount: asInt(json['messageCount']),
      docCount: asInt(json['docCount']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'blogCount': blogCount,
        'essayCount': essayCount,
        'projectCount': projectCount,
        'messageCount': messageCount,
        'docCount': docCount,
      };
}
