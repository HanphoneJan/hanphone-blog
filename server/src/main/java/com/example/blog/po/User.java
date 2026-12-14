package com.example.blog.po;

import com.fasterxml.jackson.annotation.JsonIgnore;
import com.fasterxml.jackson.annotation.JsonProperty;
import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import lombok.*;

import jakarta.persistence.*;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;

@Entity
@Table(name = "t_user")
@JsonIgnoreProperties(value = { "hibernateLazyInitializer"})
// 替换@Data注解，手动排除关联字段
@Getter
@Setter
@EqualsAndHashCode(exclude = "blogs") // 排除blogs字段
@ToString(exclude = "blogs") // 排除blogs字段
public class User {
    @Id
    @GeneratedValue
    private Long id;
    private String nickname;

    @Column(name = "username")
    private String username;

    @Column(name="password")
    @JsonProperty(access = JsonProperty.Access.WRITE_ONLY)
    private String password;

    @Column(name="email")
    private String email;

    private String avatar;
    private String loginProvince;
    private String loginCity;
    private String loginLat;
    private String loginLng;
    private String type;
    private Boolean isOnline = false;
    @Temporal(TemporalType.TIMESTAMP)
    private Date createTime;

    @Temporal(TemporalType.TIMESTAMP)
    private Date updateTime;

    @Temporal(TemporalType.TIMESTAMP)
    private Date lastLoginTime;

    /** 密码版本：改密码时 +1，用来让旧 access token 立即失效（见 PasswordVersionService） */
    @JsonIgnore
    @Column(name = "password_version")
    private Integer passwordVersion = 0;

    /**
     * 兼容哈希：bcrypt(md5(明文))。
     *
     * 迁移期专用（2026-12 评估 I-02）：新口令用 Argon2id 存在 `password`，
     * 还没升级的老客户端只发 md5，靠这一列继续登录；一两个版本后删除。
     */
    @JsonIgnore
    @Column(name = "password_legacy")
    private String passwordLegacy;

    /** 客户端送来的 md5（新客户端与明文一起发，用来告诉服务端「password 是明文」），不落库 */
    @Transient
    @JsonProperty(access = JsonProperty.Access.WRITE_ONLY)
    private String passwordMd5;

    private String githubId;
    private String googleId;
    private String oauthProvider;

    @OneToMany(mappedBy = "user")
    @JsonIgnore
    private List<Blog> blogs = new ArrayList<>();
}
