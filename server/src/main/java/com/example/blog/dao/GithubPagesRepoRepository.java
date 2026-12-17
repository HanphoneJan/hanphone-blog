package com.example.blog.dao;

import com.example.blog.po.GithubPagesRepo;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface GithubPagesRepoRepository extends JpaRepository<GithubPagesRepo, String> {
    List<GithubPagesRepo> findAllByOrderByNameAsc();
}
