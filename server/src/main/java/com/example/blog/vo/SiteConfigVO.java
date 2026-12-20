package com.example.blog.vo;

import lombok.Data;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 站点展示配置（公开读取 / 后台编辑共用）。
 */
@Data
public class SiteConfigVO {

    private Profile profile = new Profile();
    private List<SocialLink> socialLinks = new ArrayList<>();
    /** key -> 链接（如 docs / releases） */
    private Map<String, LinkItem> externalLinks = new LinkedHashMap<>();
    /** key -> 链接（如 atlas / privateChat） */
    private Map<String, LinkItem> internalLinks = new LinkedHashMap<>();
    private Footer footer = new Footer();
    private Seo seo = new Seo();

    @Data
    public static class Profile {
        private String name;
        private String avatar;
        private String description;
        private String techDirection;
        private String signature;
    }

    @Data
    public static class SocialLink {
        private String platform;
        private String url;
        private String label;
    }

    @Data
    public static class LinkItem {
        private String href;
        private String text;
    }

    @Data
    public static class Footer {
        private String qrImage;
        private String email;
        private String github;
        private String bilibili;
        private String icpUrl;
        private String icpNumber;
        private String psbUrl;
        private String psbNumber;
        private String releasesUrl;
        private String siteStartDate;
    }

    @Data
    public static class Seo {
        private String name;
        private String shortName;
        private String description;
        private List<String> keywords = new ArrayList<>();
        private Author author = new Author();
        private Social social = new Social();
        private Images images = new Images();
        private String locale;
        private String language;
        private String category;
    }

    @Data
    public static class Author {
        private String name;
        private String alternateName;
        private String email;
    }

    @Data
    public static class Social {
        private String github;
        private String twitter;
        private String bilibili;
    }

    @Data
    public static class Images {
        private String ogImage;
        private String avatar;
        private String favicon;
    }
}
