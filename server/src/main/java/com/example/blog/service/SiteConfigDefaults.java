package com.example.blog.service;

import com.example.blog.vo.SiteConfigVO;

/**
 * 站点配置默认值：仅用于新库首次初始化与读取异常兜底。
 * 当前线上值已通过迁移初始化进数据库，后台修改后以数据库为准。
 */
public final class SiteConfigDefaults {

    private SiteConfigDefaults() {
    }

    public static SiteConfigVO create() {
        return create("", "");
    }

    public static SiteConfigVO create(String fileBaseUrl) {
        return create(fileBaseUrl, "");
    }

    /**
     * @param fileBaseUrl 对外文件域（如 https://file.hanphone.cn），空则使用站内相对路径
     * @param docsUrl 技术文档站地址，空则使用站内 /docs
     */
    public static SiteConfigVO create(String fileBaseUrl, String docsUrl) {
        String base = fileBaseUrl == null ? "" : fileBaseUrl.trim().replaceAll("/+$", "");
        String docs = (docsUrl == null || docsUrl.isBlank()) ? "http://localhost:3000/docs" : docsUrl.trim();
        if (!docs.endsWith("/")) docs = docs + "/";

        SiteConfigVO.Profile profile = new SiteConfigVO.Profile();
        profile.setName("寒枫");
        profile.setAvatar(fileUrl(base, "/images/zhuxun.jpg"));
        profile.setDescription("一个焦虑于找工作的大学生");
        profile.setTechDirection("Agent应用、全栈开发");
        profile.setSignature("不鹜于虚声");

        SiteConfigVO cfg = new SiteConfigVO();
        cfg.setProfile(profile);
        cfg.getSocialLinks().add(link("email", "mailto:janhizian@qq.com", "Email"));
        cfg.getSocialLinks().add(link("github", "https://github.com/HanphoneJan/", "GitHub"));
        cfg.getSocialLinks().add(link("bilibili", "https://space.bilibili.com/649062555/", "Bilibili"));

        cfg.getExternalLinks().put("docs", item(docs, "技术文档站"));
        cfg.getExternalLinks().put("releases", item("https://github.com/HanphoneJan/hanphone-blog/releases", "客户端下载"));

        cfg.getInternalLinks().put("atlas", item("/atlas", "照片墙"));
        cfg.getInternalLinks().put("privateChat", item("/chat", "私信"));

        SiteConfigVO.Footer footer = cfg.getFooter();
        footer.setQrImage(fileUrl(base, "/images/云林有风公众号.jpg"));
        footer.setEmail("Janhizian@163.com");
        footer.setGithub("https://github.com/HanphoneJan/");
        footer.setBilibili("https://space.bilibili.com/649062555/");
        footer.setIcpUrl("https://beian.miit.gov.cn/");
        footer.setIcpNumber("粤ICP备2024325722号-2");
        footer.setPsbUrl("https://beian.mps.gov.cn/#/query/webSearch?code=44128302000378");
        footer.setPsbNumber("粤公网安备44128302000378号");
        footer.setReleasesUrl("https://github.com/HanphoneJan/hanphone-blog/releases");
        footer.setSiteStartDate("2025-01-01T00:00:00+08:00");

        SiteConfigVO.Seo seo = cfg.getSeo();
        seo.setName("云林有风");
        seo.setShortName("云林有风");
        seo.setDescription("寒枫的个人博客 | Hanphone's Blog | 分享Agent开发、前端开发、全栈开发、机器学习等技术文章，记录项目经验、生活经历，探究AI应用，探索自我发展。");
        seo.setKeywords(new java.util.ArrayList<>(java.util.List.of(
                "寒枫", "云林有风", "Hanphone", "个人博客", "技术博客", "前端开发", "React", "Next.js",
                "TypeScript", "Node.js", "Python", "Java", "Javascript", "全栈开发", "后端有风",
                "机器学习", "Web开发", "编程学习", "技术分享")));
        seo.getAuthor().setName("寒枫");
        seo.getAuthor().setAlternateName("Hanphone");
        seo.getAuthor().setEmail("janhizian@qq.com");
        seo.getSocial().setGithub("https://github.com/hanphonejan");
        seo.getSocial().setTwitter("@hanphone");
        seo.getSocial().setBilibili("");
        seo.getImages().setOgImage("/og-image.png");
        seo.getImages().setAvatar("/avatar.png");
        seo.getImages().setFavicon("/favicon.ico");
        seo.setLocale("zh_CN");
        seo.setLanguage("zh-CN");
        seo.setCategory("technology");

        return cfg;
    }

    private static String fileUrl(String base, String path) {
        return base == null || base.isEmpty() ? path : base + path;
    }

    private static SiteConfigVO.SocialLink link(String platform, String url, String label) {
        SiteConfigVO.SocialLink l = new SiteConfigVO.SocialLink();
        l.setPlatform(platform);
        l.setUrl(url);
        l.setLabel(label);
        return l;
    }

    private static SiteConfigVO.LinkItem item(String href, String text) {
        SiteConfigVO.LinkItem i = new SiteConfigVO.LinkItem();
        i.setHref(href);
        i.setText(text);
        return i;
    }
}
