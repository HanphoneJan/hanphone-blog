package com.example.blog.github;

import org.apache.commons.logging.Log;
import org.apache.commons.logging.LogFactory;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * GitHub 展示数据采集触发器：异步执行，避免后台请求超时；同一时间只允许一个任务运行。
 */
@Service
public class GithubShowcaseTriggerService {

    private static final Log log = LogFactory.getLog(GithubShowcaseTriggerService.class);

    private final GithubShowcaseService showcaseService;

    private final ExecutorService executor = Executors.newSingleThreadExecutor(r -> {
        Thread t = new Thread(r, "github-showcase-collect");
        t.setDaemon(true);
        return t;
    });

    private final AtomicBoolean running = new AtomicBoolean(false);
    private volatile String lastFinishedAt;
    private volatile Map<String, Object> lastResult;

    public GithubShowcaseTriggerService(GithubShowcaseService showcaseService) {
        this.showcaseService = showcaseService;
    }

    public boolean isRunning() {
        return running.get();
    }

    public String getLastFinishedAt() {
        return lastFinishedAt;
    }

    public Map<String, Object> getLastResult() {
        return lastResult;
    }

    /** 异步触发一次采集；若已在运行返回 false。 */
    public boolean trigger(String triggerType) {
        if (!running.compareAndSet(false, true)) {
            return false;
        }
        executor.submit(() -> {
            try {
                lastResult = showcaseService.collectAll(triggerType);
            } catch (Exception e) {
                log.error("GitHub 展示数据采集任务异常", e);
                lastResult = Map.of("error", String.valueOf(e.getMessage()));
            } finally {
                lastFinishedAt = Instant.now().toString();
                running.set(false);
            }
        });
        return true;
    }

    public boolean trigger() {
        return trigger("MANUAL");
    }
}
