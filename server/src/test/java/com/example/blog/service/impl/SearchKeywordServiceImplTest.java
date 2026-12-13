package com.example.blog.service.impl;

import com.example.blog.dao.SearchKeywordRepository;
import com.example.blog.dao.TagRepository;
import com.example.blog.po.SearchKeyword;
import com.example.blog.po.Tag;
import com.example.blog.service.SearchKeywordService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.Pageable;

import java.util.Collections;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * 「猜你想搜」的数据层：只统计关键词，不碰用户；表空时回落到热门标签。
 */
class SearchKeywordServiceImplTest {

    private SearchKeywordRepository keywordRepository;
    private TagRepository tagRepository;
    private SearchKeywordService service;

    @BeforeEach
    void setUp() {
        keywordRepository = mock(SearchKeywordRepository.class);
        tagRepository = mock(TagRepository.class);
        service = new SearchKeywordServiceImpl(keywordRepository, tagRepository);
    }

    @Test
    void record_ignoresBlankKeyword() {
        service.record("   ");
        verify(keywordRepository, never()).increment(anyString());
    }

    @Test
    void record_incrementsExistingKeyword() {
        when(keywordRepository.increment("python")).thenReturn(1);

        service.record("  python ");

        verify(keywordRepository).increment("python");
        verify(keywordRepository, never()).save(any());
    }

    @Test
    void record_insertsFirstRowWhenMissing() {
        when(keywordRepository.increment("flutter")).thenReturn(0);

        service.record("flutter");

        verify(keywordRepository).save(any(SearchKeyword.class));
    }

    @Test
    void record_truncatesTo32Chars() {
        String longWord = "a".repeat(40);
        when(keywordRepository.increment(longWord.substring(0, 32))).thenReturn(1);

        service.record(longWord);

        verify(keywordRepository).increment(longWord.substring(0, 32));
    }

    @Test
    void hot_returnsKeywordsWhenTableHasEnough() {
        when(keywordRepository.findByOrderByCntDescLastAtDesc(any(Pageable.class)))
                .thenReturn(List.of(row("python"), row("android")));

        List<String> result = service.hot(2);

        assertEquals(List.of("python", "android"), result);
        verify(tagRepository, never()).findTopByBlogCount(any());
    }

    @Test
    void hot_fallsBackToTagsWhenTableEmpty() {
        when(keywordRepository.findByOrderByCntDescLastAtDesc(any(Pageable.class)))
                .thenReturn(Collections.emptyList());
        when(tagRepository.findTopByBlogCount(any(Pageable.class)))
                .thenReturn(List.of(tag("深度学习"), tag("后端"), tag("")));

        List<String> result = service.hot(3);

        assertEquals(List.of("深度学习", "后端"), result);
        assertTrue(result.size() < 3);
    }

    private SearchKeyword row(String keyword) {
        SearchKeyword keyword0 = new SearchKeyword();
        keyword0.setKeyword(keyword);
        keyword0.setCnt(1);
        return keyword0;
    }

    private Tag tag(String name) {
        Tag tag = new Tag();
        tag.setName(name);
        return tag;
    }
}
