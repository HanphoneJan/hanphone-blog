package com.example.blog.github;

import com.example.blog.dao.GithubPagesRepoRepository;
import com.example.blog.dao.GithubStarRepository;
import org.apache.commons.logging.Log;
import org.apache.commons.logging.LogFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.stereotype.Component;

/**
 * 首次部署引导：表为空时启动后异步跑一轮采集，不用等每日 03:40 或后台手动点。
 *
 * <p>只在 `t_github_star` 或 `t_github_pages_repo` 还没有数据时触发（空库首次启动、
 * 或上次采集从未成功），已有数据时重启不会打扰 GitHub API。</p>
 */
@Component
public class GithubShowcaseBootstrap implements ApplicationRunner {

    private static final Log log = LogFactory.getLog(GithubShowcaseBootstrap.class);

    private final GithubStarRepository starRepository;
    private final GithubPagesRepoRepository pagesRepoRepository;
    private final GithubShowcaseTriggerService triggerService;

    public GithubShowcaseBootstrap(GithubStarRepository starRepository,
                                   GithubPagesRepoRepository pagesRepoRepository,
                                   GithubShowcaseTriggerService triggerService) {
        this.starRepository = starRepository;
        this.pagesRepoRepository = pagesRepoRepository;
        this.triggerService = triggerService;
    }

    @Override
    public void run(ApplicationArguments args) {
        try {
            if (starRepository.count() > 0 && pagesRepoRepository.count() > 0) {
                return;
            }
            boolean started = triggerService.trigger("STARTUP");
            log.info("GitHub 展示数据为空，启动后自动采集" + (started ? "已开始" : "未触发（任务进行中）"));
        } catch (Exception e) {
            log.warn("GitHub 展示数据启动采集检查失败（忽略）：" + e.getMessage());
        }
    }
}
