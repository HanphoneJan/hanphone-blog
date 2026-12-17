package com.example.blog.github;

import org.apache.commons.logging.Log;
import org.apache.commons.logging.LogFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/**
 * GitHub Stars / 开源项目每日采集调度（cron 由 {@code github.collect.cron} 配置，默认每日 03:40，
 * 与 03:30 的洞察采集错开）。
 */
@Component
public class GithubShowcaseScheduler {

    private static final Log log = LogFactory.getLog(GithubShowcaseScheduler.class);

    private final GithubShowcaseTriggerService triggerService;

    @Value("${github.collect.enabled:true}")
    private boolean enabled;

    public GithubShowcaseScheduler(GithubShowcaseTriggerService triggerService) {
        this.triggerService = triggerService;
    }

    @Scheduled(cron = "${github.collect.cron:0 40 3 * * *}")
    public void scheduledCollect() {
        if (!enabled) {
            log.info("GitHub 展示数据采集已关闭（github.collect.enabled=false）");
            return;
        }
        boolean started = triggerService.trigger("SCHEDULED");
        log.info("GitHub 展示数据定时采集" + (started ? "已开始" : "跳过：任务正在进行中"));
    }
}
