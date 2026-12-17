package com.example.blog.github;

import com.example.blog.dao.GithubPagesRepoRepository;
import com.example.blog.dao.GithubStarRepository;
import com.example.blog.dao.GithubStarTagRepository;
import com.example.blog.po.GithubPagesRepo;
import com.example.blog.po.GithubStar;
import com.example.blog.po.GithubStarTag;
import com.example.blog.vo.GithubAdminStarVO;
import com.example.blog.vo.GithubAdminStarsVO;
import com.example.blog.vo.GithubPagesRepoVO;
import com.example.blog.vo.GithubPagesVO;
import com.example.blog.vo.GithubStarVO;
import com.example.blog.vo.GithubStarsVO;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.apache.commons.logging.Log;
import org.apache.commons.logging.LogFactory;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Date;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;

/**
 * GitHub Stars / 开源项目展示数据：采集编排 + 公开只读查询 + 后台维护。
 */
@Service
public class GithubShowcaseService {

    private static final Log log = LogFactory.getLog(GithubShowcaseService.class);

    private final GithubShowcaseCollector collector;
    private final GithubShowcaseStore store;
    private final GithubStarRepository starRepository;
    private final GithubStarTagRepository tagRepository;
    private final GithubPagesRepoRepository pagesRepoRepository;
    private final ObjectMapper objectMapper;

    public GithubShowcaseService(GithubShowcaseCollector collector,
                                 GithubShowcaseStore store,
                                 GithubStarRepository starRepository,
                                 GithubStarTagRepository tagRepository,
                                 GithubPagesRepoRepository pagesRepoRepository,
                                 ObjectMapper objectMapper) {
        this.collector = collector;
        this.store = store;
        this.starRepository = starRepository;
        this.tagRepository = tagRepository;
        this.pagesRepoRepository = pagesRepoRepository;
        this.objectMapper = objectMapper;
    }

    /**
     * 执行一轮采集：Stars 与 Pages 仓库彼此隔离，单个失败保留旧数据。
     */
    public Map<String, Object> collectAll(String triggerType) {
        Map<String, Object> summary = new LinkedHashMap<>();
        summary.put("trigger", triggerType);
        summary.put("startedAt", Instant.now().toString());

        try {
            List<GithubStarData> stars = collector.fetchStars();
            summary.put("stars", store.replaceStars(stars));
        } catch (Exception e) {
            summary.put("starsError", truncate(e.getMessage(), 500));
            log.warn("GitHub Stars 采集失败，保留旧数据：" + e.getMessage());
        }

        try {
            List<GithubPagesRepoData> pages = collector.fetchPagesRepos();
            summary.put("opensource", store.replacePages(pages));
        } catch (Exception e) {
            summary.put("opensourceError", truncate(e.getMessage(), 500));
            log.warn("GitHub Pages 仓库采集失败，保留旧数据：" + e.getMessage());
        }

        summary.put("finishedAt", Instant.now().toString());
        log.info("GitHub 展示数据采集完成（" + triggerType + "）：" + summary);
        return summary;
    }

    /** 公开接口：Stars 列表 + 标签映射 + 置顶 id 列表。 */
    public GithubStarsVO getStars() {
        List<GithubStar> repos = starRepository.findAllByOrderBySortIndexAscIdAsc();
        Map<Long, List<String>> tags = loadTags();
        Map<Long, List<String>> tagsForFound = new LinkedHashMap<>();
        for (GithubStar repo : repos) {
            List<String> repoTags = tags.get(repo.getId());
            if (repoTags != null && !repoTags.isEmpty()) {
                tagsForFound.put(repo.getId(), repoTags);
            }
        }
        List<GithubStarVO> reposVo = repos.stream().map(this::toStarVO).toList();
        List<Long> pinned = repos.stream()
                .filter(GithubStar::isPinned)
                .map(GithubStar::getId)
                .toList();
        return new GithubStarsVO(formatIso(latestFetchedStars(repos)), reposVo.size(), reposVo, tagsForFound, pinned);
    }

    /** 公开接口：启用 GitHub Pages 的个人仓库列表。 */
    public GithubPagesVO getPagesRepos() {
        List<GithubPagesRepo> repos = pagesRepoRepository.findAllByOrderByNameAsc();
        List<GithubPagesRepoVO> projects = repos.stream()
                .map(r -> new GithubPagesRepoVO(r.getName(), r.getUrl(), r.getSource(), r.getStars(), r.getDescription()))
                .toList();
        return new GithubPagesVO(formatIso(latestFetchedPages(repos)), projects.size(), projects);
    }

    /** 后台接口：带标签与置顶状态的 Stars 列表。 */
    public GithubAdminStarsVO getAdminStars() {
        List<GithubStar> repos = starRepository.findAllByOrderBySortIndexAscIdAsc();
        Map<Long, List<String>> tags = loadTags();
        List<GithubAdminStarVO> rows = repos.stream().map(r -> new GithubAdminStarVO(
                r.getId(),
                r.getName(),
                r.getFullName(),
                r.getOwner(),
                r.getDescription(),
                r.getUrl(),
                r.getStars(),
                r.getLanguage(),
                parseTopics(r.getTopics()),
                formatIso(r.getUpdatedAt()),
                tags.getOrDefault(r.getId(), List.of()),
                r.isPinned()
        )).toList();
        return new GithubAdminStarsVO(formatIso(latestFetchedStars(repos)), rows.size(), rows);
    }

    public void updateTags(Long repoId, List<String> tags) {
        store.updateTags(repoId, tags);
    }

    public void updatePinned(Long repoId, boolean pinned) {
        store.updatePinned(repoId, pinned);
    }

    /** 采集状态：数据更新时间与条目数（前端后台页展示用）。 */
    public Map<String, Object> getStatus() {
        Map<String, Object> status = new LinkedHashMap<>();
        List<GithubStar> stars = starRepository.findAll();
        List<GithubPagesRepo> pages = pagesRepoRepository.findAll();
        status.put("starsCount", stars.size());
        status.put("starsLastUpdated", formatIso(latestFetchedStars(stars)));
        status.put("opensourceCount", pages.size());
        status.put("opensourceLastUpdated", formatIso(latestFetchedPages(pages)));
        return status;
    }

    private GithubStarVO toStarVO(GithubStar r) {
        return new GithubStarVO(
                r.getId(),
                r.getName(),
                r.getFullName(),
                r.getOwner(),
                r.getDescription(),
                r.getUrl(),
                r.getStars(),
                r.getLanguage(),
                parseTopics(r.getTopics()),
                formatIso(r.getUpdatedAt())
        );
    }

    private Map<Long, List<String>> loadTags() {
        Map<Long, List<String>> tags = new LinkedHashMap<>();
        for (GithubStarTag t : tagRepository.findAllByOrderByRepoIdAscIdAsc()) {
            tags.computeIfAbsent(t.getRepoId(), k -> new ArrayList<>()).add(t.getTag());
        }
        return tags;
    }

    private List<String> parseTopics(String topics) {
        if (topics == null || topics.isBlank()) {
            return List.of();
        }
        try {
            List<String> parsed = objectMapper.readValue(topics, new TypeReference<List<String>>() {});
            return parsed == null ? List.of() : parsed;
        } catch (Exception e) {
            return List.of();
        }
    }

    private static Date latestFetchedStars(List<GithubStar> repos) {
        Date max = null;
        for (GithubStar r : repos) {
            if (r.getFetchedAt() != null && (max == null || r.getFetchedAt().after(max))) {
                max = r.getFetchedAt();
            }
        }
        return max;
    }

    private static Date latestFetchedPages(List<GithubPagesRepo> repos) {
        Date max = null;
        for (GithubPagesRepo r : repos) {
            if (r.getFetchedAt() != null && (max == null || r.getFetchedAt().after(max))) {
                max = r.getFetchedAt();
            }
        }
        return max;
    }

    private static String formatIso(Date date) {
        return date == null ? null : Instant.ofEpochMilli(date.getTime()).toString();
    }

    private static String truncate(String text, int max) {
        if (text == null) {
            return null;
        }
        return text.length() <= max ? text : text.substring(0, max);
    }
}
