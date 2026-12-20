package com.example.blog.web;

import com.example.blog.po.Result;
import com.example.blog.po.StatusCode;
import com.example.blog.service.SiteConfigService;
import com.example.blog.vo.SiteConfigVO;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 公开读取站点展示配置（首页侧栏、关于页、页脚、SEO 元数据）。
 */
@RestController
public class SiteConfigShowController {

    private final SiteConfigService siteConfigService;

    public SiteConfigShowController(SiteConfigService siteConfigService) {
        this.siteConfigService = siteConfigService;
    }

    @GetMapping("/site-config")
    public Result<SiteConfigVO> getSiteConfig() {
        return new Result<>(true, StatusCode.OK, "获取站点配置成功", siteConfigService.getConfig());
    }
}
