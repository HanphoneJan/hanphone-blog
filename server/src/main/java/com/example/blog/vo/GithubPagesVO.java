package com.example.blog.vo;

import java.util.List;

/**
 * 开源项目页聚合返回。
 */
public record GithubPagesVO(
        String lastUpdated,
        int count,
        List<GithubPagesRepoVO> projects
) {
}
