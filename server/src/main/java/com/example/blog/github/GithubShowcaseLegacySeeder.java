package com.example.blog.github;

import com.example.blog.dao.GithubStarRepository;
import com.example.blog.dao.GithubStarTagRepository;
import com.example.blog.po.GithubStarTag;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.apache.commons.logging.Log;
import org.apache.commons.logging.LogFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.core.io.ClassPathResource;
import org.springframework.stereotype.Component;

import java.io.InputStream;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * 一次性迁入原文档站 {@code data/star-tags.json} 的仓库标签（243 个仓库）。
 *
 * <p>仅在「Stars 表与标签表都为空」时执行（全新库 / 迁移后首次启动、采集尚未跑过），
 * 之后后台删空标签也不会被重新灌回。仓库元数据与 pinned 仍由采集和后台维护。</p>
 */
@Component
public class GithubShowcaseLegacySeeder implements ApplicationRunner {

    private static final Log log = LogFactory.getLog(GithubShowcaseLegacySeeder.class);
    private static final String RESOURCE = "github-star-tags-legacy.json";

    private final GithubStarRepository starRepository;
    private final GithubStarTagRepository tagRepository;
    private final ObjectMapper objectMapper;

    public GithubShowcaseLegacySeeder(GithubStarRepository starRepository,
                                      GithubStarTagRepository tagRepository,
                                      ObjectMapper objectMapper) {
        this.starRepository = starRepository;
        this.tagRepository = tagRepository;
        this.objectMapper = objectMapper;
    }

    @Override
    public void run(ApplicationArguments args) {
        try {
            if (starRepository.count() > 0 || tagRepository.count() > 0) {
                return;
            }
            ClassPathResource resource = new ClassPathResource(RESOURCE);
            if (!resource.exists()) {
                return;
            }
            JsonNode root;
            try (InputStream in = resource.getInputStream()) {
                root = objectMapper.readTree(in);
            }
            JsonNode tagsNode = root.path("tags");
            if (!tagsNode.isObject()) {
                return;
            }
            List<GithubStarTag> rows = new ArrayList<>();
            Set<String> dedupe = new HashSet<>();
            for (Map.Entry<String, JsonNode> entry : tagsNode.properties()) {
                Long repoId;
                try {
                    repoId = Long.parseLong(entry.getKey());
                } catch (NumberFormatException e) {
                    continue;
                }
                if (!entry.getValue().isArray()) {
                    continue;
                }
                for (JsonNode tagNode : entry.getValue()) {
                    if (!tagNode.isTextual()) {
                        continue;
                    }
                    String tag = tagNode.asText().trim();
                    if (tag.isEmpty()) {
                        continue;
                    }
                    if (tag.length() > 64) {
                        tag = tag.substring(0, 64);
                    }
                    if (!dedupe.add(repoId + "\u0000" + tag)) {
                        continue;
                    }
                    GithubStarTag row = new GithubStarTag();
                    row.setRepoId(repoId);
                    row.setTag(tag);
                    rows.add(row);
                }
            }
            if (!rows.isEmpty()) {
                tagRepository.saveAll(rows);
                log.info("迁入旧文档站 Stars 标签：" + tagsNode.size() + " 个仓库 / " + rows.size() + " 条标签");
            }
        } catch (Exception e) {
            // 迁移数据只是默认标签，失败不影响启动与采集
            log.warn("迁入旧文档站 Stars 标签失败（忽略）：" + e.getMessage());
        }
    }
}
