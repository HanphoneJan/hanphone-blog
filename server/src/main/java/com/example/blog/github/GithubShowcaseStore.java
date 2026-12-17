package com.example.blog.github;

import com.example.blog.dao.GithubPagesRepoRepository;
import com.example.blog.dao.GithubStarRepository;
import com.example.blog.dao.GithubStarTagRepository;
import com.example.blog.po.GithubPagesRepo;
import com.example.blog.po.GithubStar;
import com.example.blog.po.GithubStarTag;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.Date;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * GitHub 展示数据的落库操作（采集替换 + 后台标签/置顶维护）。
 */
@Component
public class GithubShowcaseStore {

    private final GithubStarRepository starRepository;
    private final GithubStarTagRepository tagRepository;
    private final GithubPagesRepoRepository pagesRepoRepository;
    private final ObjectMapper objectMapper;

    public GithubShowcaseStore(GithubStarRepository starRepository,
                               GithubStarTagRepository tagRepository,
                               GithubPagesRepoRepository pagesRepoRepository,
                               ObjectMapper objectMapper) {
        this.starRepository = starRepository;
        this.tagRepository = tagRepository;
        this.pagesRepoRepository = pagesRepoRepository;
        this.objectMapper = objectMapper;
    }

    /**
     * 用最新采集结果替换 Stars 仓库：按 id upsert，保留既有的 pinned 与标签；
     * 不再出现的仓库连同标签一起删掉。
     */
    @Transactional
    public int replaceStars(List<GithubStarData> data) {
        Date now = new Date();
        Map<Long, GithubStar> existing = new LinkedHashMap<>();
        for (GithubStar star : starRepository.findAll()) {
            existing.put(star.getId(), star);
        }

        List<GithubStar> toSave = new ArrayList<>();
        Set<Long> seen = new LinkedHashSet<>();
        int index = 1;
        for (GithubStarData d : data) {
            if (d.id() == null || !seen.add(d.id())) {
                continue;
            }
            GithubStar star = existing.remove(d.id());
            if (star == null) {
                star = new GithubStar();
                star.setId(d.id());
                star.setPinned(false);
            }
            star.setName(d.name());
            star.setFullName(d.fullName());
            star.setOwner(d.owner());
            star.setDescription(d.description() == null ? "" : d.description());
            star.setUrl(d.url());
            star.setStars(d.stars() == null ? 0 : d.stars());
            star.setLanguage(d.language());
            star.setTopics(writeTopics(d.topics()));
            star.setUpdatedAt(d.updatedAt());
            star.setFetchedAt(now);
            star.setSortIndex(index++);
            toSave.add(star);
        }
        if (!toSave.isEmpty()) {
            starRepository.saveAll(toSave);
        }

        if (!existing.isEmpty()) {
            List<Long> staleIds = new ArrayList<>(existing.keySet());
            tagRepository.deleteByRepoIdIn(staleIds);
            starRepository.deleteAll(existing.values());
        }
        return toSave.size();
    }

    /** 用最新扫描结果替换 Pages 仓库：按仓库名 upsert，不再出现的删除。 */
    @Transactional
    public int replacePages(List<GithubPagesRepoData> data) {
        Date now = new Date();
        Map<String, GithubPagesRepo> existing = new LinkedHashMap<>();
        for (GithubPagesRepo repo : pagesRepoRepository.findAll()) {
            existing.put(repo.getName(), repo);
        }

        List<GithubPagesRepo> toSave = new ArrayList<>();
        for (GithubPagesRepoData d : data) {
            if (d.name() == null || d.name().isBlank()) {
                continue;
            }
            GithubPagesRepo repo = existing.remove(d.name());
            if (repo == null) {
                repo = new GithubPagesRepo();
                repo.setName(d.name());
            }
            repo.setUrl(d.url());
            repo.setSource(d.source() == null ? "unknown" : d.source());
            repo.setStars(d.stars() == null ? 0 : d.stars());
            repo.setDescription(d.description() == null ? "" : d.description());
            repo.setFetchedAt(now);
            toSave.add(repo);
        }
        if (!toSave.isEmpty()) {
            pagesRepoRepository.saveAll(toSave);
        }
        if (!existing.isEmpty()) {
            pagesRepoRepository.deleteAll(existing.values());
        }
        return toSave.size();
    }

    /** 替换某个仓库的标签（去重、去空、截断超长项）。 */
    @Transactional
    public void updateTags(Long repoId, List<String> tags) {
        GithubStar star = starRepository.findById(repoId)
                .orElseThrow(() -> new IllegalArgumentException("仓库不存在：" + repoId));
        Set<String> normalized = new LinkedHashSet<>();
        if (tags != null) {
            for (String raw : tags) {
                if (raw == null) {
                    continue;
                }
                String tag = raw.trim();
                if (tag.isEmpty()) {
                    continue;
                }
                if (tag.length() > 64) {
                    tag = tag.substring(0, 64);
                }
                normalized.add(tag);
                if (normalized.size() >= 50) {
                    break;
                }
            }
        }
        List<GithubStarTag> old = tagRepository.findByRepoIdOrderByIdAsc(star.getId());
        if (!old.isEmpty()) {
            tagRepository.deleteAll(old);
            tagRepository.flush();
        }
        if (!normalized.isEmpty()) {
            List<GithubStarTag> rows = new ArrayList<>();
            for (String tag : normalized) {
                GithubStarTag row = new GithubStarTag();
                row.setRepoId(star.getId());
                row.setTag(tag);
                rows.add(row);
            }
            tagRepository.saveAll(rows);
        }
    }

    @Transactional
    public void updatePinned(Long repoId, boolean pinned) {
        GithubStar star = starRepository.findById(repoId)
                .orElseThrow(() -> new IllegalArgumentException("仓库不存在：" + repoId));
        star.setPinned(pinned);
        starRepository.save(star);
    }

    private String writeTopics(List<String> topics) {
        try {
            return objectMapper.writeValueAsString(topics == null ? List.of() : topics);
        } catch (Exception e) {
            return "[]";
        }
    }
}
