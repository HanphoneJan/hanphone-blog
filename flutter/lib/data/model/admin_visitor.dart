import '../../core/utils/json.dart';

class AdminVisitorOverview {
  const AdminVisitorOverview({
    this.uv = 0,
    this.pv = 0,
    this.unknownRegion = 0,
    this.unknownRegionPercent = 0,
  });

  final int uv;
  final int pv;
  final int unknownRegion;
  final double unknownRegionPercent;

  factory AdminVisitorOverview.fromJson(Map<String, dynamic> json) {
    return AdminVisitorOverview(
      uv: asInt(json['uv']),
      pv: asInt(json['pv']),
      unknownRegion: asInt(json['unknownRegion']),
      unknownRegionPercent: asDouble(json['unknownRegionPercent']),
    );
  }
}

/// 访客区域。`level` = country / province。
class AdminVisitorArea {
  const AdminVisitorArea({
    this.name = '',
    this.visitorCount = 0,
    this.totalVisits = 0,
    this.level = '',
  });

  final String name;
  final int visitorCount;
  final int totalVisits;
  final String level;

  factory AdminVisitorArea.fromJson(Map<String, dynamic> json) {
    return AdminVisitorArea(
      name: asString(json['name']) ?? '',
      visitorCount: asInt(json['visitorCount']),
      totalVisits: asInt(json['totalVisits']),
      level: asString(json['level']) ?? '',
    );
  }
}

class AdminVisitorIp {
  const AdminVisitorIp({
    this.id = 0,
    this.ip = '',
    this.country,
    this.province,
    this.city,
    this.visitCount = 0,
    this.lastVisitTime,
  });

  final int id;
  final String ip;
  final String? country;
  final String? province;
  final String? city;
  final int visitCount;
  final DateTime? lastVisitTime;

  factory AdminVisitorIp.fromJson(Map<String, dynamic> json) {
    return AdminVisitorIp(
      id: asInt(json['id']),
      ip: asString(json['ip']) ?? '',
      country: asString(json['country']),
      province: asString(json['province']),
      city: asString(json['city']),
      visitCount: asInt(json['visitCount']),
      lastVisitTime: parseApiDate(json['lastVisitTime']),
    );
  }
}

class AdminVisitorPage {
  const AdminVisitorPage({
    this.content = const <AdminVisitorIp>[],
    this.totalElements = 0,
    this.totalPages = 0,
    this.number = 0,
  });

  final List<AdminVisitorIp> content;
  final int totalElements;
  final int totalPages;
  final int number;

  factory AdminVisitorPage.fromJson(Map<String, dynamic> json) {
    return AdminVisitorPage(
      content: asList(json['content'], AdminVisitorIp.fromJson),
      totalElements: asInt(json['totalElements']),
      totalPages: asInt(json['totalPages']),
      number: asInt(json['number']),
    );
  }
}
