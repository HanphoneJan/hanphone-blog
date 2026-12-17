package com.example.blog.github;

import com.fasterxml.jackson.databind.JsonNode;
import org.apache.commons.logging.Log;
import org.apache.commons.logging.LogFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.web.client.RestTemplateBuilder;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Component;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestTemplate;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;

/**
 * GitHub 展示数据采集器：收藏的 Stars 仓库 + 自己启用 GitHub Pages 的仓库。
 *
 * <p>口径与原文档站 {@code scripts/fetch-stars.js} / {@code fetch-projects.js} 一致：
 * Stars 分页拉 {@code /users/{owner}/starred}（保持返回顺序作为默认排序）；
 * Pages 仓库先列 {@code /users/{owner}/repos}，再逐个查 {@code /repos/{owner}/{repo}/pages}，
 * 只保留 200 且带 {@code html_url} 的仓库。</p>
 */
@Component
public class GithubShowcaseCollector {

    private static final Log log = LogFactory.getLog(GithubShowcaseCollector.class);

    private static final String API = "https://api.github.com";
    private static final String STAR_OWNER = "HanphoneJan";
    private static final String PAGES_OWNER = "hanphonejan";
    private static final int PER_PAGE = 100;
    private static final int MAX_PAGES = 20;

    private final RestTemplate restTemplate;

    @Value("${github.collect.token:${hot.github.token:}}")
    private String token;

    public GithubShowcaseCollector(RestTemplateBuilder restTemplateBuilder) {
        this.restTemplate = restTemplateBuilder
                .setConnectTimeout(Duration.ofSeconds(10))
                .setReadTimeout(Duration.ofSeconds(30))
                .build();
    }

    /** 拉取用户全部 starred 仓库（按 GitHub 返回顺序）。 */
    public List<GithubStarData> fetchStars() throws Exception {
        List<GithubStarData> out = new ArrayList<>();
        for (int page = 1; page <= MAX_PAGES; page++) {
            String url = API + "/users/" + STAR_OWNER + "/starred?per_page=" + PER_PAGE + "&page=" + page;
            JsonNode arr = getArrayWithRetry(url);
            for (JsonNode repo : arr) {
                out.add(mapStar(repo));
            }
            log.info("GitHub Stars 第 " + page + " 页：" + arr.size() + " 条");
            if (arr.size() < PER_PAGE) {
                break;
            }
            if (page < MAX_PAGES) {
                sleep(300);
            }
        }
        if (out.isEmpty()) {
            throw new IllegalStateException("GitHub Stars 返回为空，放弃本次采集");
        }
        return out;
    }

    /** 扫描用户仓库，收集启用了 GitHub Pages 的仓库。 */
    public List<GithubPagesRepoData> fetchPagesRepos() throws Exception {
        List<JsonNode> repos = new ArrayList<>();
        for (int page = 1; page <= MAX_PAGES; page++) {
            String url = API + "/users/" + PAGES_OWNER + "/repos?per_page=" + PER_PAGE
                    + "&page=" + page + "&sort=updated";
            JsonNode arr = getArrayWithRetry(url);
            for (JsonNode repo : arr) {
                repos.add(repo);
            }
            if (arr.size() < PER_PAGE) {
                break;
            }
        }

        List<GithubPagesRepoData> projects = new ArrayList<>();
        int checked = 0;
        for (JsonNode repo : repos) {
            String name = repo.path("name").asText();
            String owner = repo.path("owner").path("login").asText(PAGES_OWNER);
            checked++;
            JsonNode pages = fetchPages(owner, name);
            if (pages != null) {
                String htmlUrl = textOrNull(pages.get("html_url"));
                if (htmlUrl != null && !htmlUrl.isBlank()) {
                    projects.add(new GithubPagesRepoData(
                            name,
                            htmlUrl,
                            textOrEmpty(pages.path("source").get("branch")),
                            repo.path("stargazers_count").asInt(0),
                            textOrEmpty(repo.get("description"))
                    ));
                }
            }
            if (checked % 3 == 0) {
                sleep(300);
            }
        }
        projects.sort((a, b) -> a.name().compareToIgnoreCase(b.name()));
        log.info("GitHub Pages 仓库扫描完成：检查 " + repos.size() + " 个，命中 " + projects.size() + " 个");
        return projects;
    }

    /** 返回 Pages 信息；未启用（404）返回 null；限流等异常抛出以放弃整轮采集。 */
    private JsonNode fetchPages(String owner, String repo) throws Exception {
        String url = API + "/repos/" + owner + "/" + repo + "/pages";
        try {
            ResponseEntity<JsonNode> res = exchange(url, HttpMethod.GET);
            return res.getBody();
        } catch (HttpClientErrorException.NotFound e) {
            return null;
        } catch (HttpClientErrorException e) {
            int status = e.getStatusCode().value();
            if (status == 403 || status == 429) {
                throw new IllegalStateException("GitHub API 限流（HTTP " + status + "）", e);
            }
            log.debug("检查 " + repo + " 的 Pages 返回 HTTP " + status + "，跳过");
            return null;
        }
    }

    private JsonNode getArrayWithRetry(String url) throws Exception {
        Exception last = null;
        for (int attempt = 1; attempt <= 3; attempt++) {
            try {
                ResponseEntity<JsonNode> res = exchange(url, HttpMethod.GET);
                JsonNode body = res.getBody();
                if (body == null || !body.isArray()) {
                    throw new IllegalStateException("GitHub API 返回非数组：" + url);
                }
                return body;
            } catch (HttpClientErrorException e) {
                throw e;
            } catch (Exception e) {
                last = e;
                if (attempt < 3) {
                    sleep(1000L * attempt);
                }
            }
        }
        throw last;
    }

    private ResponseEntity<JsonNode> exchange(String url, HttpMethod method) {
        HttpHeaders headers = new HttpHeaders();
        headers.setAccept(List.of(MediaType.parseMediaType("application/vnd.github+json")));
        headers.set("User-Agent", "hanphone-blog-github-showcase");
        headers.set("X-GitHub-Api-Version", "2022-11-28");
        if (token != null && !token.isBlank()) {
            headers.setBearerAuth(token.trim());
        }
        return restTemplate.exchange(url, method, new HttpEntity<>(headers), JsonNode.class);
    }

    private GithubStarData mapStar(JsonNode repo) {
        List<String> topics = new ArrayList<>();
        JsonNode topicsNode = repo.get("topics");
        if (topicsNode != null && topicsNode.isArray()) {
            for (JsonNode t : topicsNode) {
                if (t.isTextual()) {
                    topics.add(t.asText());
                }
            }
        }
        Date updatedAt = new Date();
        String updatedText = textOrNull(repo.get("updated_at"));
        if (updatedText != null) {
            try {
                updatedAt = Date.from(Instant.parse(updatedText));
            } catch (Exception ignored) {
                // 解析失败保留当前时间，不因单条脏数据中断整轮采集
            }
        }
        return new GithubStarData(
                repo.path("id").asLong(),
                textOrEmpty(repo.get("name")),
                textOrEmpty(repo.get("full_name")),
                textOrEmpty(repo.path("owner").get("login")),
                textOrEmpty(repo.get("description")),
                textOrEmpty(repo.get("html_url")),
                repo.path("stargazers_count").asInt(0),
                textOrNull(repo.get("language")),
                topics,
                updatedAt
        );
    }

    private static String textOrEmpty(JsonNode node) {
        if (node == null || node.isNull() || node.isMissingNode()) {
            return "";
        }
        return node.asText("");
    }

    private static String textOrNull(JsonNode node) {
        if (node == null || node.isNull() || node.isMissingNode()) {
            return null;
        }
        String text = node.asText();
        return text.isBlank() ? null : text;
    }

    private static void sleep(long millis) {
        try {
            Thread.sleep(millis);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException("采集被中断", e);
        }
    }
}
