package com.example.blog.po;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * 搜索关键词热度（「猜你想搜」的数据来源）。
 *
 * <p>只累加「关键词 → 次数」，不记用户、不记 IP、不记原始请求，避免变成行为日志表。
 * 同一关键词唯一一条，重复搜索只让 {@code cnt} 加一。</p>
 *
 * <p>`ddl-auto=update` 会自动建表；表为空时 {@code SearchKeywordService#hot} 回落到热门标签。</p>
 */
@Data
@Entity
@Table(name = "t_search_keyword",
        indexes = @Index(name = "idx_search_keyword_rank", columnList = "cnt,last_at"))
@JsonIgnoreProperties(value = {"hibernateLazyInitializer"})
public class SearchKeyword {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    /** 归一化后的关键词（去空白、截断 32 字），唯一 */
    @Column(name = "keyword", nullable = false, unique = true, length = 64)
    private String keyword;

    /** 累计搜索次数 */
    @Column(name = "cnt", nullable = false)
    private Integer cnt = 0;

    /** 最近一次被搜索的时间：次数相同时按它排序 */
    @Column(name = "last_at")
    private LocalDateTime lastAt;

    @Column(name = "create_time")
    private LocalDateTime createTime;
}
