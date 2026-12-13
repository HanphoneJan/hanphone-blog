package com.example.blog.dao;

import com.example.blog.po.SearchKeyword;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Repository
public interface SearchKeywordRepository extends JpaRepository<SearchKeyword, Long> {

    /** 热门关键词：次数优先，同次数按最近搜索时间 */
    List<SearchKeyword> findByOrderByCntDescLastAtDesc(Pageable pageable);

    /**
     * 原子累加：并发搜索同一词不会丢计数，也省去先查后写的竞态。
     * 返回 0 表示该词还不存在，由调用方插入首行。
     */
    @Modifying
    @Transactional
    @Query("update SearchKeyword k set k.cnt = k.cnt + 1, k.lastAt = CURRENT_TIMESTAMP where k.keyword = :keyword")
    int increment(@Param("keyword") String keyword);

    boolean existsByKeyword(String keyword);
}
