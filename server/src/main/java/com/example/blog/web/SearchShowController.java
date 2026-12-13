package com.example.blog.web;

import com.example.blog.po.Result;
import com.example.blog.service.SearchKeywordService;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

/**
 * 搜索热度（公开接口，客户端搜索页用）：
 *
 * <ul>
 *   <li>{@code POST /search/keyword} —— 提交搜索时上报一次，只累加计数，不记用户/IP</li>
 *   <li>{@code GET  /search/hot} —— 「猜你想搜」：热门关键词，表为空时回落到热门标签</li>
 * </ul>
 */
@RestController
@RequestMapping("/search")
public class SearchShowController {

    private static final int DEFAULT_HOT_LIMIT = 8;

    private final SearchKeywordService keywordService;

    public SearchShowController(SearchKeywordService keywordService) {
        this.keywordService = keywordService;
    }

    @PostMapping("/keyword")
    public Result<Boolean> record(@RequestBody Map<String, String> body) {
        // 旁路统计：无论成功与否都返回 true，客户端不需要重试，也不该因此报错
        keywordService.record(body == null ? null : body.get("keyword"));
        return new Result<>(true, 200, "ok", true);
    }

    @GetMapping("/hot")
    public Result<List<String>> hot(@RequestParam(required = false, defaultValue = "8") int limit) {
        int size = limit < 1 ? DEFAULT_HOT_LIMIT : Math.min(limit, 20);
        return new Result<>(true, 200, "获取热门搜索成功", keywordService.hot(size));
    }
}
