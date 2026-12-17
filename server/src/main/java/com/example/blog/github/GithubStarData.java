package com.example.blog.github;

import java.util.Date;
import java.util.List;

/**
 * 采集到的单条 GitHub 收藏仓库数据（落库前的中间结构）。
 */
public record GithubStarData(
        Long id,
        String name,
        String fullName,
        String owner,
        String description,
        String url,
        Integer stars,
        String language,
        List<String> topics,
        Date updatedAt
) {
}
