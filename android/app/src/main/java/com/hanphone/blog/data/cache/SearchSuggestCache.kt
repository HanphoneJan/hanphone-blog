package com.hanphone.blog.data.cache

/**
 * 「猜你想搜」进程内缓存（关键词 → 词表，6 小时）。
 *
 * 为什么需要：`/search/hot` 服务端只要 3ms，但从手机经 CDN 单程实测 1.5–2s；
 * 每次进搜索页都等它，观感就是「猜你想搜要延迟一下才出现」。
 * 这里只做进程级缓存（App 冷启动时由 `BlogApplication` 预取一次），
 * 不做磁盘持久化：热词本身随时会变，过期旧词比空着更糟。
 */
object SearchSuggestCache {

    private const val TTL_MS = 6 * 60 * 60 * 1000L

    @Volatile
    var words: List<String> = emptyList()
        private set

    @Volatile
    private var fetchedAt = 0L

    fun isFresh(): Boolean =
        words.isNotEmpty() && System.currentTimeMillis() - fetchedAt < TTL_MS

    fun put(list: List<String>) {
        val clean = list.map { it.trim() }.filter { it.isNotEmpty() }
        if (clean.isEmpty()) return
        words = clean
        fetchedAt = System.currentTimeMillis()
    }
}
