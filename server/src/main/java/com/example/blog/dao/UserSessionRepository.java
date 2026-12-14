package com.example.blog.dao;

import com.example.blog.po.UserSession;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.Date;
import java.util.List;
import java.util.Optional;

@Repository
public interface UserSessionRepository extends JpaRepository<UserSession, Long> {

    Optional<UserSession> findFirstByRefreshHash(String refreshHash);

    /** 命中「上一枚」说明客户端拿的是已经轮换掉的旧令牌 —— 视为泄露 */
    Optional<UserSession> findFirstByPrevHash(String prevHash);

    Optional<UserSession> findFirstBySid(String sid);

    List<UserSession> findByUserIdOrderByLastUsedAtDescCreatedAtDesc(Long userId);

    List<UserSession> findByUserIdAndRevokedAtIsNullAndExpiresAtAfter(Long userId, Date now);

    /** 原子轮换：只有 refreshHash 仍是旧值、未吊销、未过期时才能改成功（防并发双花） */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update UserSession s set s.prevHash = :oldHash, s.refreshHash = :newHash, " +
            "s.lastUsedAt = :now, s.userAgent = :userAgent, s.ip = :ip " +
            "where s.refreshHash = :oldHash and s.revokedAt is null and s.expiresAt > :now")
    int rotateRefresh(@Param("oldHash") String oldHash,
                      @Param("newHash") String newHash,
                      @Param("now") Date now,
                      @Param("userAgent") String userAgent,
                      @Param("ip") String ip);

    @Modifying
    @Query("update UserSession s set s.revokedAt = :at, s.revokedReason = :reason " +
            "where s.userId = :userId and s.revokedAt is null")
    int revokeAllByUserId(@Param("userId") Long userId,
                          @Param("at") Date at,
                          @Param("reason") String reason);

    @Modifying
    @Query("update UserSession s set s.revokedAt = :at, s.revokedReason = :reason " +
            "where s.userId = :userId and s.sid <> :keepSid and s.revokedAt is null")
    int revokeAllByUserIdExceptSid(@Param("userId") Long userId,
                                   @Param("keepSid") String keepSid,
                                   @Param("at") Date at,
                                   @Param("reason") String reason);

    @Modifying
    @Query("delete from UserSession s where s.expiresAt < :before")
    int deleteExpired(@Param("before") Date before);
}
