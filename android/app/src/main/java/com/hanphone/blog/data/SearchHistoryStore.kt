package com.hanphone.blog.data

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.squareup.moshi.JsonAdapter
import com.squareup.moshi.Moshi
import com.squareup.moshi.Types
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withContext
import java.lang.reflect.Type

/** 本机搜索记录最多保留条数（去重后，最近优先） */
const val SEARCH_HISTORY_LIMIT = 10

/**
 * 纯逻辑：把 [word] 并进历史列表——去重（同一关键词只留一条，忽略大小写）、
 * 最近优先（新词排最前）、最多 [limit] 条。
 *
 * 单独抽成顶层函数是为了能在 JVM 单测里直接验（不碰 DataStore / Android API）。
 */
fun mergeSearchHistory(
    existing: List<String>,
    word: String,
    limit: Int = SEARCH_HISTORY_LIMIT
): List<String> {
    val w = word.trim()
    if (w.isEmpty()) return existing.take(limit)
    return (listOf(w) + existing.filterNot { it.trim().equals(w, ignoreCase = true) }).take(limit)
}

/**
 * 本机搜索记录（仅存本机，不上传）。
 *
 * 只负责「存/取历史词」；展示与「猜你想搜」（后端热搜）都在搜索页，历史为空时整块不显示。
 * 基于 DataStore（Preferences），列表以 JSON 存在 `search_history` 这一个 key 里。
 * 在 `BlogApplication.onCreate` 里调 [init] 注入 Context（与 ContentStore/ImageCaches 同一套写法）。
 */
object SearchHistoryStore {

    private val KEY = stringPreferencesKey("search_history")

    /**
     * DataStore 实例（进程级单例）。
     * 写成 object 内的成员扩展属性：object 本身是单例，等价于 Settings.kt 里的顶层扩展；
     * 好处是只有真正用到历史时才初始化，纯逻辑单测不受影响。
     */
    private val Context.historyStore: DataStore<Preferences> by
        preferencesDataStore(name = "search_history")

    private val listType: Type = Types.newParameterizedType(List::class.java, String::class.java)
    private val listAdapter: JsonAdapter<List<String>> by lazy {
        Moshi.Builder().build().adapter(listType)
    }

    /** Application Context；null = 尚未 [init]（此时 history 为空、写入为 no-op，不崩） */
    private var appContext: Context? = null

    /** 在 Application.onCreate 中调用 */
    fun init(context: Context) {
        appContext = context.applicationContext
    }

    /** 搜索记录流：最近优先，最多 [SEARCH_HISTORY_LIMIT] 条 */
    val history: Flow<List<String>> get() {
        val ctx = appContext ?: return flowOf(emptyList())
        return ctx.historyStore.data.map { decode(it[KEY]) }
    }

    /** 记录一次搜索：去重 + 最近优先 + 上限 [SEARCH_HISTORY_LIMIT] */
    suspend fun add(word: String) {
        val w = word.trim()
        if (w.isEmpty()) return
        val ctx = appContext ?: return
        withContext(Dispatchers.IO) {
            ctx.historyStore.edit { prefs ->
                prefs[KEY] = encode(mergeSearchHistory(decode(prefs[KEY]), w))
            }
        }
    }

    /** 删除单条（长按词条） */
    suspend fun remove(word: String) {
        val ctx = appContext ?: return
        withContext(Dispatchers.IO) {
            ctx.historyStore.edit { prefs ->
                prefs[KEY] = encode(decode(prefs[KEY]).filterNot { it == word })
            }
        }
    }

    /** 清空全部（标题右侧「清空」） */
    suspend fun clear() {
        val ctx = appContext ?: return
        withContext(Dispatchers.IO) {
            ctx.historyStore.edit { prefs -> prefs.remove(KEY) }
        }
    }

    private fun decode(json: String?): List<String> {
        if (json.isNullOrBlank()) return emptyList()
        return runCatching { listAdapter.fromJson(json) }.getOrNull().orEmpty()
            .map { it.trim() }
            .filter { it.isNotEmpty() }
            .take(SEARCH_HISTORY_LIMIT)
    }

    private fun encode(list: List<String>): String =
        runCatching { listAdapter.toJson(list) }.getOrDefault("[]")
}
