package com.example.blog.vo;

import java.util.List;

/**
 * GitHub Stars 页面公开仓库条目（字段与原 docs 站 github-stars.json 对齐）。
 */
public record GithubStarVO(
        Long id,
        String name,
        String fullName,
        String owner,
        String description,
        String url,
        Integer stars,
        String language,
        List<String> topics,
        String updatedAt
) {
}
