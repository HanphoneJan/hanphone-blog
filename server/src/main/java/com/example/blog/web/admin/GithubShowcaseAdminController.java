package com.example.blog.web.admin;

import com.example.blog.github.GithubShowcaseService;
import com.example.blog.github.GithubShowcaseTriggerService;
import com.example.blog.po.Result;
import com.example.blog.po.StatusCode;
import com.example.blog.vo.GithubAdminStarsVO;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * GitHub Stars / 开源项目管理接口：异步触发采集、维护标签与置顶。
 * 受 {@code /admin/**} TokenInterceptor 保护。
 */
@RestController
@RequestMapping("/admin/github")
public class GithubShowcaseAdminController {

    private final GithubShowcaseService showcaseService;
    private final GithubShowcaseTriggerService triggerService;

    public GithubShowcaseAdminController(GithubShowcaseService showcaseService,
                                         GithubShowcaseTriggerService triggerService) {
        this.showcaseService = showcaseService;
        this.triggerService = triggerService;
    }

    /** 异步触发一次采集，立即返回；耗时任务在后台执行 */
    @PostMapping("/collect")
    public Result<Map<String, Object>> collect() {
        boolean started = triggerService.trigger("MANUAL");
        return new Result<>(true, StatusCode.OK, started ? "采集已开始" : "采集正在进行中",
                Map.of("started", started, "running", triggerService.isRunning()));
    }

    @GetMapping("/status")
    public Result<Map<String, Object>> status() {
        Map<String, Object> data = new LinkedHashMap<>();
        data.put("running", triggerService.isRunning());
        data.put("lastFinishedAt", triggerService.getLastFinishedAt());
        data.put("lastResult", triggerService.getLastResult());
        data.putAll(showcaseService.getStatus());
        return new Result<>(true, StatusCode.OK, "获取采集状态成功", data);
    }

    @GetMapping("/stars")
    public Result<GithubAdminStarsVO> stars() {
        return new Result<>(true, StatusCode.OK, "获取 GitHub Stars 成功", showcaseService.getAdminStars());
    }

    @PutMapping("/stars/{repoId}/tags")
    public Result<Void> updateTags(@PathVariable Long repoId, @RequestBody Map<String, Object> body) {
        Object raw = body.get("tags");
        if (!(raw instanceof List<?> list)) {
            return new Result<>(false, StatusCode.ERROR, "tags 必须是数组");
        }
        List<String> tags = new ArrayList<>();
        for (Object item : list) {
            if (item instanceof String s) {
                tags.add(s);
            }
        }
        try {
            showcaseService.updateTags(repoId, tags);
            return new Result<>(true, StatusCode.OK, "保存标签成功");
        } catch (IllegalArgumentException e) {
            return new Result<>(false, StatusCode.ERROR, e.getMessage());
        }
    }

    @PutMapping("/stars/{repoId}/pinned")
    public Result<Void> updatePinned(@PathVariable Long repoId, @RequestBody Map<String, Object> body) {
        Object raw = body.get("pinned");
        if (!(raw instanceof Boolean pinned)) {
            return new Result<>(false, StatusCode.ERROR, "pinned 必须是布尔值");
        }
        try {
            showcaseService.updatePinned(repoId, pinned);
            return new Result<>(true, StatusCode.OK, "保存置顶状态成功");
        } catch (IllegalArgumentException e) {
            return new Result<>(false, StatusCode.ERROR, e.getMessage());
        }
    }
}
