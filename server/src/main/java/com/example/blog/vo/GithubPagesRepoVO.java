package com.example.blog.vo;

/**
 * 开源项目页条目（原 docs 站 projects.json 字段）。
 */
public record GithubPagesRepoVO(
        String name,
        String url,
        String source,
        Integer stars,
        String description
) {
}
