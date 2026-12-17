package com.example.blog.web;

import com.example.blog.github.GithubShowcaseService;
import com.example.blog.po.Result;
import com.example.blog.po.StatusCode;
import com.example.blog.vo.GithubPagesVO;
import com.example.blog.vo.GithubStarsVO;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * GitHub Stars / 开源项目 公开只读接口。
 */
@RestController
public class GithubShowcaseController {

    private final GithubShowcaseService showcaseService;

    public GithubShowcaseController(GithubShowcaseService showcaseService) {
        this.showcaseService = showcaseService;
    }

    @GetMapping("/stars")
    public Result<GithubStarsVO> stars() {
        return new Result<>(true, StatusCode.OK, "获取 GitHub Stars 成功", showcaseService.getStars());
    }

    @GetMapping("/opensource")
    public Result<GithubPagesVO> opensource() {
        return new Result<>(true, StatusCode.OK, "获取开源项目成功", showcaseService.getPagesRepos());
    }
}
