package com.example.blog.dao;

import com.example.blog.po.GithubStarTag;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.Collection;
import java.util.List;

@Repository
public interface GithubStarTagRepository extends JpaRepository<GithubStarTag, Long> {

    List<GithubStarTag> findAllByOrderByRepoIdAscIdAsc();

    List<GithubStarTag> findByRepoIdOrderByIdAsc(Long repoId);

    @Modifying
    @Query("delete from GithubStarTag t where t.repoId = :repoId")
    void deleteByRepoId(@Param("repoId") Long repoId);

    @Modifying
    @Query("delete from GithubStarTag t where t.repoId in :repoIds")
    void deleteByRepoIdIn(@Param("repoIds") Collection<Long> repoIds);
}
