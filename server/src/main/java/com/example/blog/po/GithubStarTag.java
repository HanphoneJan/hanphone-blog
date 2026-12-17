package com.example.blog.po;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;
import lombok.Data;

/**
 * GitHub Stars 仓库的中文标签（原 docs 站 star-tags.json，后台维护）。
 */
@Data
@Entity
@Table(name = "t_github_star_tag", uniqueConstraints = {
        @UniqueConstraint(name = "uk_github_star_tag_repo_tag", columnNames = {"repo_id", "tag"})
}, indexes = {
        @Index(name = "idx_github_star_tag_repo", columnList = "repo_id")
})
public class GithubStarTag {

    @Id
    @GeneratedValue
    private Long id;

    @Column(name = "repo_id", nullable = false)
    private Long repoId;

    @Column(nullable = false, length = 64)
    private String tag;
}
