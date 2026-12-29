package com.example.blog.service;

import com.example.blog.dao.SiteConfigRepository;
import com.example.blog.po.SiteConfig;
import com.example.blog.vo.SiteConfigVO;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.cache.annotation.CacheEvict;
import org.springframework.cache.annotation.Cacheable;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Service;

import java.net.URL;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

/**
 * 站点展示配置服务：单例行（t_site_config id=1）JSON 持久化 + 校验 + 缓存。
 */
@Service
public class SiteConfigService {

    private static final Logger log = LoggerFactory.getLogger(SiteConfigService.class);
    private static final long CONFIG_ID = 1L;
    private static final int MAX_JSON_BYTES = 200 * 1024;
    private static final Pattern KEY_PATTERN = Pattern.compile("^[A-Za-z0-9_-]{1,64}$");
    private static final Pattern EMAIL_PATTERN = Pattern.compile("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$");

    private final SiteConfigRepository repository;
    private final ObjectMapper objectMapper;

    @Value("${file.public-base-url:}")
    private String filePublicBaseUrl;

    @Value("${app.docs-url:}")
    private String docsUrl;

    public SiteConfigService(SiteConfigRepository repository, ObjectMapper objectMapper) {
        this.repository = repository;
        this.objectMapper = objectMapper;
    }

    /** 首次启动把默认值落到数据库（只在表为空时执行一次，不会覆盖后台修改） */
    @EventListener(ApplicationReadyEvent.class)
    public void seedIfAbsent() {
        try {
            if (repository.existsById(CONFIG_ID)) {
                return;
            }
            saveRow(defaults());
            log.info("站点配置首次初始化完成（t_site_config）");
        } catch (Exception e) {
            log.warn("站点配置初始化失败，继续使用内置默认值: {}", e.getMessage());
        }
    }

    @Cacheable(value = "siteConfig", key = "'current'")
    public SiteConfigVO getConfig() {
        try {
            return repository.findById(CONFIG_ID)
                    .map(entity -> parse(entity.getConfigJson()))
                    .orElseGet(this::defaults);
        } catch (Exception e) {
            log.warn("读取站点配置失败，回退默认值: {}", e.getMessage());
            return defaults();
        }
    }

    @CacheEvict(value = "siteConfig", allEntries = true)
    public SiteConfigVO saveConfig(SiteConfigVO input) {
        if (input == null) {
            throw new IllegalArgumentException("配置内容不能为空");
        }
        SiteConfigVO normalized = normalize(input);
        validate(normalized);
        try {
            String json = objectMapper.writeValueAsString(normalized);
            if (json.getBytes(java.nio.charset.StandardCharsets.UTF_8).length > MAX_JSON_BYTES) {
                throw new IllegalArgumentException("配置内容过大");
            }
            saveRow(normalized);
            return normalized;
        } catch (IllegalArgumentException e) {
            throw e;
        } catch (Exception e) {
            throw new RuntimeException("保存站点配置失败", e);
        }
    }

    private void saveRow(SiteConfigVO config) throws Exception {
        SiteConfig entity = repository.findById(CONFIG_ID).orElseGet(() -> {
            SiteConfig c = new SiteConfig();
            c.setId(CONFIG_ID);
            return c;
        });
        entity.setConfigJson(objectMapper.writeValueAsString(config));
        repository.save(entity);
    }

    private SiteConfigVO parse(String json) {
        try {
            SiteConfigVO vo = objectMapper.readValue(json, SiteConfigVO.class);
            return vo == null ? defaults() : mergeDefaults(vo);
        } catch (Exception e) {
            log.warn("解析站点配置失败，回退默认值: {}", e.getMessage());
            return defaults();
        }
    }

    private SiteConfigVO defaults() {
        return SiteConfigDefaults.create(filePublicBaseUrl, docsUrl);
    }

    /** 老数据缺字段时用默认值补齐 / 列表字段保证非 null */
    private SiteConfigVO mergeDefaults(SiteConfigVO vo) {
        SiteConfigVO defaults = defaults();
        if (vo.getProfile() == null) vo.setProfile(defaults.getProfile());
        if (vo.getSocialLinks() == null) vo.setSocialLinks(new ArrayList<>());
        if (vo.getExternalLinks() == null) vo.setExternalLinks(new LinkedHashMap<>());
        if (vo.getInternalLinks() == null) vo.setInternalLinks(new LinkedHashMap<>());
        if (vo.getFooter() == null) vo.setFooter(defaults.getFooter());
        if (vo.getSeo() == null) vo.setSeo(defaults.getSeo());
        SiteConfigVO.Seo seo = vo.getSeo();
        if (seo.getAuthor() == null) seo.setAuthor(defaults.getSeo().getAuthor());
        if (seo.getSocial() == null) seo.setSocial(defaults.getSeo().getSocial());
        if (seo.getImages() == null) seo.setImages(defaults.getSeo().getImages());
        if (seo.getKeywords() == null) seo.setKeywords(new ArrayList<>());
        return vo;
    }

    private SiteConfigVO normalize(SiteConfigVO in) {
        SiteConfigVO out = new SiteConfigVO();
        SiteConfigVO.Profile p = in.getProfile() == null ? new SiteConfigVO.Profile() : in.getProfile();
        SiteConfigVO.Profile np = out.getProfile();
        np.setName(trim(p.getName()));
        np.setAvatar(trim(p.getAvatar()));
        np.setDescription(trim(p.getDescription()));
        np.setTechDirection(trim(p.getTechDirection()));
        np.setSignature(trim(p.getSignature()));

        out.setSocialLinks(new ArrayList<>());
        if (in.getSocialLinks() != null) {
            for (SiteConfigVO.SocialLink raw : in.getSocialLinks()) {
                if (raw == null) continue;
                SiteConfigVO.SocialLink link = new SiteConfigVO.SocialLink();
                link.setPlatform(trim(raw.getPlatform()));
                link.setUrl(trim(raw.getUrl()));
                link.setLabel(trim(raw.getLabel()));
                out.getSocialLinks().add(link);
            }
        }

        out.setExternalLinks(normalizeLinks(in.getExternalLinks()));
        out.setInternalLinks(normalizeLinks(in.getInternalLinks()));

        SiteConfigVO.Footer f = in.getFooter() == null ? new SiteConfigVO.Footer() : in.getFooter();
        SiteConfigVO.Footer nf = out.getFooter();
        nf.setQrImage(trim(f.getQrImage()));
        nf.setEmail(trim(f.getEmail()));
        nf.setGithub(trim(f.getGithub()));
        nf.setBilibili(trim(f.getBilibili()));
        nf.setIcpUrl(trim(f.getIcpUrl()));
        nf.setIcpNumber(trim(f.getIcpNumber()));
        nf.setPsbUrl(trim(f.getPsbUrl()));
        nf.setPsbNumber(trim(f.getPsbNumber()));
        nf.setReleasesUrl(trim(f.getReleasesUrl()));
        nf.setSiteStartDate(trim(f.getSiteStartDate()));

        SiteConfigVO.Seo s = in.getSeo() == null ? new SiteConfigVO.Seo() : in.getSeo();
        SiteConfigVO.Seo ns = out.getSeo();
        ns.setName(trim(s.getName()));
        ns.setShortName(trim(s.getShortName()));
        ns.setDescription(trim(s.getDescription()));
        List<String> keywords = new ArrayList<>();
        if (s.getKeywords() != null) {
            for (String k : s.getKeywords()) {
                String kw = trim(k);
                if (!kw.isEmpty()) keywords.add(kw);
            }
        }
        ns.setKeywords(keywords);
        SiteConfigVO.Author a = s.getAuthor() == null ? new SiteConfigVO.Author() : s.getAuthor();
        ns.getAuthor().setName(trim(a.getName()));
        ns.getAuthor().setAlternateName(trim(a.getAlternateName()));
        ns.getAuthor().setEmail(trim(a.getEmail()));
        SiteConfigVO.Social so = s.getSocial() == null ? new SiteConfigVO.Social() : s.getSocial();
        ns.getSocial().setGithub(trim(so.getGithub()));
        ns.getSocial().setTwitter(trim(so.getTwitter()));
        ns.getSocial().setBilibili(trim(so.getBilibili()));
        SiteConfigVO.Images im = s.getImages() == null ? new SiteConfigVO.Images() : s.getImages();
        ns.getImages().setOgImage(trim(im.getOgImage()));
        ns.getImages().setAvatar(trim(im.getAvatar()));
        ns.getImages().setFavicon(trim(im.getFavicon()));
        ns.setLocale(trim(s.getLocale()));
        ns.setLanguage(trim(s.getLanguage()));
        ns.setCategory(trim(s.getCategory()));
        return out;
    }

    private Map<String, SiteConfigVO.LinkItem> normalizeLinks(Map<String, SiteConfigVO.LinkItem> raw) {
        Map<String, SiteConfigVO.LinkItem> out = new LinkedHashMap<>();
        if (raw == null) return out;
        for (Map.Entry<String, SiteConfigVO.LinkItem> e : raw.entrySet()) {
            if (e.getKey() == null || e.getValue() == null) continue;
            SiteConfigVO.LinkItem item = new SiteConfigVO.LinkItem();
            item.setHref(trim(e.getValue().getHref()));
            item.setText(trim(e.getValue().getText()));
            out.put(e.getKey().trim(), item);
        }
        return out;
    }

    private void validate(SiteConfigVO c) {
        requireText("站点名称", c.getSeo().getName(), 100);
        requireLen("站点头像", c.getProfile().getAvatar(), 1024);
        requireLen("个人描述", c.getProfile().getDescription(), 2000);
        requireLen("技术方向", c.getProfile().getTechDirection(), 1000);
        requireLen("个性签名", c.getProfile().getSignature(), 500);

        if (c.getSocialLinks().size() > 30) {
            throw new IllegalArgumentException("社交链接最多 30 条");
        }
        for (SiteConfigVO.SocialLink l : c.getSocialLinks()) {
            if (l.getPlatform().isEmpty() || !KEY_PATTERN.matcher(l.getPlatform()).matches()) {
                throw new IllegalArgumentException("社交平台标识不合法（仅允许字母、数字、下划线、连字符）");
            }
            if (l.getUrl().isEmpty() || !isAllowedUrl(l.getUrl(), true, false)) {
                throw new IllegalArgumentException("社交链接地址不合法: " + l.getUrl());
            }
            requireLen("社交链接名称", l.getLabel(), 100);
        }

        validateLinks("外部链接", c.getExternalLinks(), true);
        validateLinks("站内链接", c.getInternalLinks(), false);

        SiteConfigVO.Footer f = c.getFooter();
        if (!isAllowedUrl(f.getQrImage(), false, true)) {
            throw new IllegalArgumentException("公众号二维码地址不合法");
        }
        if (!f.getEmail().isEmpty() && !EMAIL_PATTERN.matcher(f.getEmail()).matches()) {
            throw new IllegalArgumentException("联系邮箱格式不正确");
        }
        if (!isAllowedUrl(f.getGithub(), true, false)) {
            throw new IllegalArgumentException("GitHub 链接不合法");
        }
        if (!isAllowedUrl(f.getBilibili(), true, false)) {
            throw new IllegalArgumentException("Bilibili 链接不合法");
        }
        if (!isAllowedUrl(f.getIcpUrl(), false, true)) {
            throw new IllegalArgumentException("ICP 备案链接不合法");
        }
        if (!isAllowedUrl(f.getPsbUrl(), false, true)) {
            throw new IllegalArgumentException("公安备案链接不合法");
        }
        if (!isAllowedUrl(f.getReleasesUrl(), true, false)) {
            throw new IllegalArgumentException("客户端下载链接不合法");
        }
        requireLen("备案号", f.getIcpNumber(), 200);
        requireLen("公安备案号", f.getPsbNumber(), 200);
        if (!f.getSiteStartDate().isEmpty() && !isIsoDate(f.getSiteStartDate())) {
            throw new IllegalArgumentException("站点开始运行时间需为 ISO 8601 格式");
        }

        SiteConfigVO.Seo s = c.getSeo();
        requireLen("站点简称", s.getShortName(), 100);
        requireLen("站点描述", s.getDescription(), 2000);
        requireLen("作者名", s.getAuthor().getName(), 100);
        requireLen("作者备用名", s.getAuthor().getAlternateName(), 100);
        if (!s.getAuthor().getEmail().isEmpty() && !EMAIL_PATTERN.matcher(s.getAuthor().getEmail()).matches()) {
            throw new IllegalArgumentException("作者邮箱格式不正确");
        }
        if (s.getKeywords().size() > 100) {
            throw new IllegalArgumentException("SEO 关键词最多 100 个");
        }
        for (String k : s.getKeywords()) {
            requireLen("SEO 关键词", k, 100);
        }
        if (!isAllowedUrl(s.getImages().getOgImage(), false, true)) {
            throw new IllegalArgumentException("OG 图片地址不合法");
        }
        if (!isAllowedUrl(s.getImages().getAvatar(), false, true)) {
            throw new IllegalArgumentException("作者头像地址不合法");
        }
        if (!isAllowedUrl(s.getImages().getFavicon(), false, true)) {
            throw new IllegalArgumentException("Favicon 地址不合法");
        }
        requireLen("locale", s.getLocale(), 64);
        requireLen("语言", s.getLanguage(), 64);
        requireLen("站点分类", s.getCategory(), 64);
    }

    private void validateLinks(String label, Map<String, SiteConfigVO.LinkItem> links, boolean external) {
        if (links.size() > 30) {
            throw new IllegalArgumentException(label + "最多 30 条");
        }
        for (Map.Entry<String, SiteConfigVO.LinkItem> e : links.entrySet()) {
            if (!KEY_PATTERN.matcher(e.getKey()).matches()) {
                throw new IllegalArgumentException(label + "标识不合法: " + e.getKey());
            }
            SiteConfigVO.LinkItem item = e.getValue();
            requireText(label + "名称", item.getText(), 100);
            if (external) {
                if (item.getHref().isEmpty() || !isAllowedUrl(item.getHref(), true, false)) {
                    throw new IllegalArgumentException(label + "地址不合法: " + item.getHref());
                }
            } else if (!isAllowedInternalPath(item.getHref())) {
                throw new IllegalArgumentException(label + "必须是站内路径（以 / 开头）: " + item.getHref());
            }
        }
    }

    private boolean isAllowedInternalPath(String href) {
        if (href.isEmpty() || !href.startsWith("/") || href.startsWith("//")) return false;
        return href.chars().noneMatch(ch -> ch < 0x20 || ch == ' ');
    }

    private boolean isAllowedUrl(String value, boolean allowMailto, boolean allowRelative) {
        if (value.isEmpty()) return true;
        if (value.chars().anyMatch(ch -> ch < 0x20 || ch == ' ')) return false;
        if (allowRelative && value.startsWith("/") && !value.startsWith("//")) return true;
        if (allowMailto && value.regionMatches(true, 0, "mailto:", 0, 7)) {
            return value.length() > 7;
        }
        try {
            URL u = new URL(value);
            return ("http".equalsIgnoreCase(u.getProtocol()) || "https".equalsIgnoreCase(u.getProtocol()))
                    && u.getHost() != null && !u.getHost().isEmpty();
        } catch (Exception e) {
            return false;
        }
    }

    private boolean isIsoDate(String value) {
        try {
            OffsetDateTime.parse(value);
            return true;
        } catch (Exception ignored) {
            try {
                Instant.parse(value);
                return true;
            } catch (Exception e) {
                return false;
            }
        }
    }

    private void requireText(String label, String value, int max) {
        if (value == null || value.isEmpty()) {
            throw new IllegalArgumentException(label + "不能为空");
        }
        requireLen(label, value, max);
    }

    private void requireLen(String label, String value, int max) {
        if (value != null && value.length() > max) {
            throw new IllegalArgumentException(label + "过长（最多 " + max + " 个字符）");
        }
    }

    private String trim(String value) {
        return value == null ? "" : value.trim();
    }
}
