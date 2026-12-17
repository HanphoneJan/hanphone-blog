package com.example.blog.dao;

import com.example.blog.po.GithubStar;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface GithubStarRepository extends JpaRepository<GithubStar, Long> {
    List<GithubStar> findAllByOrderBySortIndexAscIdAsc();
}
