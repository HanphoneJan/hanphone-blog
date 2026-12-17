package com.example.blog.github;

/**
 * 采集到的单条启用 GitHub Pages 的个人仓库数据。
 */
public record GithubPagesRepoData(
        String name,
        String url,
        String source,
        Integer stars,
        String description
) {
}
