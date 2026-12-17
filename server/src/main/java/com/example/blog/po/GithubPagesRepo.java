package com.example.blog.po;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import lombok.Data;

import java.util.Date;

/**
 * 启用了 GitHub Pages 的个人仓库（原 docs 站 projects.json，即「开源项目」页数据）。
 *
 * <p>主键为仓库名；每日采集时按名称 upsert，未再出现的仓库删除。</p>
 */
@Data
@Entity
@Table(name = "t_github_pages_repo")
@JsonIgnoreProperties(value = {"hibernateLazyInitializer"})
public class GithubPagesRepo {

    @Id
    private String name;

    /** GitHub Pages 的 html_url（由 pages 接口返回，不手工拼域名） */
    private String url;

    /** Pages 发布分支 */
    private String source;

    private Integer stars;

    @Column(columnDefinition = "TEXT")
    private String description;

    /** 本行最后一次采集时间 */
    @Column(name = "fetched_at")
    private Date fetchedAt;
}
