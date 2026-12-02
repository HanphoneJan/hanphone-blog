/// 本地缓存按功能分组，数据管理页据此分项统计与清理。
///
/// 分组只由缓存 key 前缀推导，新增缓存 key 时记得在 [CacheGroups.of] 里归类，
/// 否则会落到 [CacheGroup.other]。
enum CacheGroup { home, blog, essay, doc, chat, project, hot, other }

abstract final class CacheGroups {
  /// 数据管理页的展示顺序。
  static const List<CacheGroup> ordered = <CacheGroup>[
    CacheGroup.home,
    CacheGroup.blog,
    CacheGroup.essay,
    CacheGroup.doc,
    CacheGroup.chat,
    CacheGroup.project,
    CacheGroup.hot,
    CacheGroup.other,
  ];

  static CacheGroup of(String key) {
    // 首页列表 key 是 `blogs.`，正文 key 是 `blog.`，必须先判断复数。
    if (key.startsWith('blogs.')) return CacheGroup.home;
    if (key.startsWith('blog.')) return CacheGroup.blog;
    if (key == 'home.v1' ||
        key.startsWith('site-stats.') ||
        key.startsWith('visit-count.')) {
      return CacheGroup.home;
    }
    if (key.startsWith('essay')) return CacheGroup.essay;
    if (key.startsWith('doc.')) return CacheGroup.doc;
    if (key.startsWith('chat.')) return CacheGroup.chat;
    if (key.startsWith('project')) return CacheGroup.project;
    if (key.startsWith('hot.')) return CacheGroup.hot;
    return CacheGroup.other;
  }
}
