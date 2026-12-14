package com.example.blog.po;

import com.fasterxml.jackson.annotation.JsonIgnore;
import com.fasterxml.jackson.annotation.JsonProperty;
import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import lombok.Data;
import lombok.NoArgsConstructor;

import jakarta.persistence.*;
import java.util.Date;

@Data
@Entity
@NoArgsConstructor
@Table(name = "t_comment", indexes = {
        @Index(name = "idx_comment_create_time", columnList = "create_time")
})
@JsonIgnoreProperties(value = {"hibernateLazyInitializer"})
public class Comment {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    private Long userId;
    private String nickname;

    /**
     * 评论者邮箱：只在写入（提交评论）时接收，序列化时一律不输出。
     *
     * 公开接口曾按博客 ID 直接回传评论者邮箱（2026-12 安全评估 M-01），
     * 可被用来枚举/撞库。管理端如需邮箱请走单独的 DTO。
     */
    @JsonProperty(access = JsonProperty.Access.WRITE_ONLY)
    private String email;
    private String content;
    private String avatar;

    @Temporal(TemporalType.TIMESTAMP)
    private Date createTime;

    @ManyToOne
    private Blog blog = new Blog();

    @ManyToOne
    @JsonIgnore //防止循环引用
    private Comment parentComment;

    private boolean adminComment;

    @JsonIgnoreProperties({ "comments"})
    public Blog getBlog() {
        return blog;
    }

    @Override
    public String toString() {
        return "Comment{" +
                "id=" + id +
                ", nickname='" + nickname + '\'' +
                ", email='" + email + '\'' +
                ", content='" + content + '\'' +
                ", avatar='" + avatar + '\'' +
                ", createTime=" + createTime +
                ", adminComment=" + adminComment +
                '}';
    }
}
