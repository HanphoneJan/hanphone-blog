package com.example.blog.service.impl;

import com.example.blog.dao.SearchKeywordRepository;
import com.example.blog.dao.TagRepository;
import com.example.blog.po.SearchKeyword;
import com.example.blog.po.Tag;
import com.example.blog.service.SearchKeywordService;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Collectors;

@Slf4j
@Service
public class SearchKeywordServiceImpl implements SearchKeywordService {

    /** 词条上限：再长就不是搜索词了，也避免脏数据撑爆列 */
    private static final int MAX_KEYWORD_LENGTH = 32;
    /** 热度表为空时，用热门标签兜底的条数上限 */
    private static final int FALLBACK_TAG_LIMIT = 8;

    private final SearchKeywordRepository keywordRepository;
    private final TagRepository tagRepository;

    public SearchKeywordServiceImpl(SearchKeywordRepository keywordRepository,
                                    TagRepository tagRepository) {
        this.keywordRepository = keywordRepository;
        this.tagRepository = tagRepository;
    }

    @Override
    @Transactional
    public void record(String keyword) {
        String normalized = normalize(keyword);
        if (normalized == null) {
            return;
        }
        try {
            if (keywordRepository.increment(normalized) > 0) {
                return;
            }
            // 首次出现：插入首行。并发下唯一约束会挡住重复插入，捕获后忽略即可。
            SearchKeyword row = new SearchKeyword();
            row.setKeyword(normalized);
            row.setCnt(1);
            row.setLastAt(LocalDateTime.now());
            row.setCreateTime(LocalDateTime.now());
            keywordRepository.save(row);
        } catch (Exception e) {
            // 热度统计是可选的旁路：任何失败都不能影响搜索本身
            log.warn("记录搜索关键词失败: {} ({})", normalized, e.getMessage());
        }
    }

    @Override
    public List<String> hot(int limit) {
        int size = Math.max(1, Math.min(limit, 20));
        List<SearchKeyword> rows = keywordRepository
                .findByOrderByCntDescLastAtDesc(PageRequest.of(0, size));
        List<String> words = rows.stream()
                .map(SearchKeyword::getKeyword)
                .filter(word -> word != null && !word.isBlank())
                .collect(Collectors.toCollection(ArrayList::new));
        if (words.size() >= size) {
            return words;
        }
        // 表为空（或不够）时用热门标签补齐：标签本身就是「大家会搜的词」
        for (Tag tag : tagRepository.findTopByBlogCount(PageRequest.of(0, FALLBACK_TAG_LIMIT))) {
            if (tag.getName() == null || tag.getName().isBlank()) {
                continue;
            }
            if (!words.contains(tag.getName())) {
                words.add(tag.getName());
            }
            if (words.size() >= size) {
                break;
            }
        }
        return words;
    }

    /** 去空白、折叠空格、截断；空词返回 null */
    private String normalize(String keyword) {
        if (keyword == null) {
            return null;
        }
        String trimmed = keyword.trim().replaceAll("\\s+", " ");
        if (trimmed.isEmpty()) {
            return null;
        }
        return trimmed.length() > MAX_KEYWORD_LENGTH
                ? trimmed.substring(0, MAX_KEYWORD_LENGTH)
                : trimmed;
    }
}
