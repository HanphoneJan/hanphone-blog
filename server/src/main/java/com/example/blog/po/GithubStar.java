package com.example.blog.po;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import lombok.Data;

import java.util.Date;

/**
 * GitHub Stars 收藏仓库（每日由 {@code github.collect.cron} 采集刷新）。
 *
 * <p>主键沿用 GitHub 仓库 id（稳定不变），标签存放在 {@link GithubStarTag}，
 * pinned 标记由后台维护，采集只更新仓库元数据、不覆盖 pinned。</p>
 */
@Data
@Entity
@Table(name = "t_github_star", indexes = {
        @Index(name = "idx_github_star_pinned", columnList = "pinned")
})
@JsonIgnoreProperties(value = {"hibernateLazyInitializer"})
public class GithubStar {

    /** GitHub 仓库 id */
    @Id
    private Long id;

    private String name;

    @Column(name = "full_name")
    private String fullName;

    private String owner;

    @Column(columnDefinition = "TEXT")
    private String description;

    private String url;

    private Integer stars;

    private String language;

    /** JSON 数组字符串，如 ["neovim","lua"] */
    @Column(columnDefinition = "TEXT")
    private String topics;

    /** GitHub 仓库上次 push 时间（原 updatedAt 字段） */
    @Column(name = "updated_at")
    private Date updatedAt;

    /** 本行最后一次采集时间 */
    @Column(name = "fetched_at")
    private Date fetchedAt;

    /** 收藏顺序：GitHub starred 接口的返回顺序，默认排序按它走 */
    @Column(name = "sort_index")
    private Integer sortIndex;

    /** 是否置顶（后台维护） */
    @Column(name = "pinned")
    private boolean pinned = false;
}
