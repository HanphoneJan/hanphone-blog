package com.example.blog.web;

import com.example.blog.service.SearchKeywordService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.util.List;

import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * 路径契约：客户端就是按 /search/keyword 与 /search/hot 接的，这里把它钉住。
 */
class SearchShowControllerTest {

    private SearchKeywordService keywordService;
    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        keywordService = mock(SearchKeywordService.class);
        mockMvc = MockMvcBuilders.standaloneSetup(new SearchShowController(keywordService)).build();
    }

    @Test
    void recordKeyword_postsAndAlwaysSucceeds() throws Exception {
        mockMvc.perform(post("/search/keyword")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"keyword\":\"python\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.flag").value(true))
                .andExpect(jsonPath("$.data").value(true));

        verify(keywordService).record("python");
    }

    @Test
    void hot_returnsKeywords() throws Exception {
        when(keywordService.hot(anyInt())).thenReturn(List.of("python", "深度学习"));

        mockMvc.perform(get("/search/hot").param("limit", "2"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.flag").value(true))
                .andExpect(jsonPath("$.data[0]").value("python"))
                .andExpect(jsonPath("$.data[1]").value("深度学习"));

        verify(keywordService).hot(eq(2));
    }
}
