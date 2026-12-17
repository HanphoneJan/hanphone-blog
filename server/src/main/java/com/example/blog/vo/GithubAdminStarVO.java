package com.example.blog.vo;

import java.util.List;

/**
 * 后台 Stars 管理条目：在公开字段之外附带标签与置顶状态。
 */
public record GithubAdminStarVO(
        Long id,
        String name,
        String fullName,
        String owner,
        String description,
        String url,
        Integer stars,
        String language,
        List<String> topics,
        String updatedAt,
        List<String> tags,
        boolean pinned
) {
}
