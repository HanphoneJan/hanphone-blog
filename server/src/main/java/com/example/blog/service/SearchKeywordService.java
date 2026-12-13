package com.example.blog.service;

import java.util.List;

/**
 * 搜索关键词热度：客户端每次「提交搜索」时上报一次，搜索页用它渲染「猜你想搜」。
 */
public interface SearchKeywordService {

    /**
     * 记一次搜索。空白词直接忽略；超过 32 字的截断。失败只记日志，不影响搜索本身。
     */
    void record(String keyword);

    /**
     * 热门关键词（最多 limit 条）。表为空（刚上线 / 清过数据）时回落到热门标签，
     * 保证首页搜索页的「猜你想搜」不会空着。
     */
    List<String> hot(int limit);
}
