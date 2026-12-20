package com.example.blog.service;

import com.example.blog.dao.SiteConfigRepository;
import com.example.blog.po.SiteConfig;
import com.example.blog.vo.SiteConfigVO;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class SiteConfigServiceTest {

    @Mock
    private SiteConfigRepository repository;

    private SiteConfigService service;

    @BeforeEach
    void setUp() {
        service = new SiteConfigService(repository, new ObjectMapper());
    }

    @Test
    void getConfig_missingRow_returnsDefaults() {
        when(repository.findById(1L)).thenReturn(Optional.empty());

        SiteConfigVO cfg = service.getConfig();

        assertEquals("寒枫", cfg.getProfile().getName());
        assertEquals("云林有风", cfg.getSeo().getName());
        assertEquals("email", cfg.getSocialLinks().get(0).getPlatform());
        assertFalse(cfg.getSocialLinks().stream().anyMatch(l -> "x".equals(l.getPlatform()) || "youtube".equals(l.getPlatform())));
    }

    @Test
    void saveConfig_persistsNormalizedJson() throws Exception {
        SiteConfigVO input = SiteConfigDefaults.create();
        input.getProfile().setName("  新名字  ");
        input.getSeo().setName("  新站点  ");
        when(repository.findById(1L)).thenReturn(Optional.empty());
        when(repository.save(any(SiteConfig.class))).thenAnswer(inv -> inv.getArgument(0));

        SiteConfigVO saved = service.saveConfig(input);

        assertEquals("新名字", saved.getProfile().getName());
        assertEquals("新站点", saved.getSeo().getName());
        ArgumentCaptor<SiteConfig> captor = ArgumentCaptor.forClass(SiteConfig.class);
        verify(repository).save(captor.capture());
        assertTrue(captor.getValue().getConfigJson().contains("新站点"));
        assertEquals(1L, captor.getValue().getId());
    }

    @Test
    void saveConfig_rejectsJavascriptUrl() {
        SiteConfigVO input = SiteConfigDefaults.create();
        input.getSocialLinks().get(0).setUrl("javascript:alert(1)");

        IllegalArgumentException ex = assertThrows(IllegalArgumentException.class, () -> service.saveConfig(input));
        assertTrue(ex.getMessage().contains("社交链接地址不合法"));
        verify(repository, never()).save(any());
    }

    @Test
    void saveConfig_rejectsInvalidEmailAndInternalLink() {
        SiteConfigVO input = SiteConfigDefaults.create();
        input.getFooter().setEmail("not-an-email");
        assertThrows(IllegalArgumentException.class, () -> service.saveConfig(input));

        SiteConfigVO input2 = SiteConfigDefaults.create();
        input2.getInternalLinks().get("atlas").setHref("https://evil.example/x");
        assertThrows(IllegalArgumentException.class, () -> service.saveConfig(input2));
    }

    @Test
    void saveConfig_rejectsBadDate() {
        SiteConfigVO input = SiteConfigDefaults.create();
        input.getFooter().setSiteStartDate("yesterday");
        assertThrows(IllegalArgumentException.class, () -> service.saveConfig(input));
    }
}
