package com.example.blog.vo;

import java.util.List;
import java.util.Map;

/**
 * GitHub Stars 页面聚合返回：仓库列表 + 仓库 id -> 标签映射 + 置顶仓库 id 列表。
 */
public record GithubStarsVO(
        String lastUpdated,
        int count,
        List<GithubStarVO> repositories,
        Map<Long, List<String>> tags,
        List<Long> pinned
) {
}
