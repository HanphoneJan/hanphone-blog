package com.example.blog.vo;

import java.util.List;

/**
 * 后台 Stars 管理列表返回。
 */
public record GithubAdminStarsVO(
        String lastUpdated,
        int count,
        List<GithubAdminStarVO> repositories
) {
}
