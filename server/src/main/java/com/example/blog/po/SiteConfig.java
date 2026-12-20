package com.example.blog.po;

import jakarta.persistence.*;
import lombok.Data;

import java.util.Date;

/**
 * 站点展示配置（单例，id 固定为 1）。
 *
 * <p>配置内容按分组以 JSON 文本存储，包含个人展示资料、社交/外部/站内链接、页脚联系方式与备案信息、站点身份与 SEO 配置。</p>
 */
@Data
@Entity
@Table(name = "t_site_config")
public class SiteConfig {

    @Id
    private Long id;

    @Column(name = "config_json", columnDefinition = "TEXT", nullable = false)
    private String configJson;

    @Temporal(TemporalType.TIMESTAMP)
    @Column(name = "updated_at")
    private Date updatedAt;

    @PrePersist
    @PreUpdate
    public void touch() {
        updatedAt = new Date();
    }
}
