package com.example.blog.web.admin;

import com.example.blog.po.Result;
import com.example.blog.po.StatusCode;
import com.example.blog.service.SiteConfigService;
import com.example.blog.vo.SiteConfigVO;
import org.springframework.web.bind.annotation.*;

/**
 * 后台读取/保存站点展示配置。受 {@code /admin/**} TokenInterceptor 保护。
 */
@RestController
@RequestMapping("/admin/site-config")
public class SiteConfigAdminController {

    private final SiteConfigService siteConfigService;

    public SiteConfigAdminController(SiteConfigService siteConfigService) {
        this.siteConfigService = siteConfigService;
    }

    @GetMapping
    public Result<SiteConfigVO> getConfig() {
        return new Result<>(true, StatusCode.OK, "获取站点配置成功", siteConfigService.getConfig());
    }

    @PutMapping
    public Result<SiteConfigVO> saveConfig(@RequestBody SiteConfigVO body) {
        try {
            SiteConfigVO saved = siteConfigService.saveConfig(body);
            return new Result<>(true, StatusCode.OK, "保存站点配置成功", saved);
        } catch (IllegalArgumentException e) {
            return new Result<>(false, StatusCode.ERROR, e.getMessage(), null);
        } catch (Exception e) {
            return new Result<>(false, StatusCode.ERROR, "保存站点配置失败", null);
        }
    }
}
