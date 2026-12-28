package com.xlr.k.pages

import io.ktor.client.HttpClient
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.request.post
import io.ktor.client.request.preparePost
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsChannel
import io.ktor.client.statement.bodyAsText
import io.ktor.http.isSuccess
import io.ktor.utils.io.readUTF8Line
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

// 只按直连接口选协议。自定义域名、中转和其他厂商绝不拿去试探异步路径。
private const val TASK_BASE = "https://open.bigmodel.cn/api/paas/v4"
internal fun supportsTaskApi(c: LlmCfg) = c.wire == "direct" && c.base.trimEnd('/') == TASK_BASE

internal class ReadingIssue(message: String) : Exception(message)
private fun JsonObject.str(k: String) = (get(k) as? JsonPrimitive)?.contentOrNull.orEmpty()
private fun JsonObject.obj(k: String) = get(k) as? JsonObject
private fun JsonObject.choice() = (get("choices") as? JsonArray)?.firstOrNull() as? JsonObject
private fun parseObject(raw: String): JsonObject? =
    runCatching { Json.parseToJsonElement(raw) as? JsonObject }.getOrNull()

/** 正常结束必须有协议结束信号和非空正文。单纯 EOF、错误帧、截断都只留草稿。 */
internal class AnswerStream(private val onText: (String) -> Unit) {
    private val text = StringBuilder()
    private var finished = false

    fun line(raw: String): Boolean {
        val data = when {
            raw.startsWith("data:") -> raw.substring(5).trim()
            raw.startsWith("{") -> raw.trim() // 有些兼容端点直接发完整 JSON
            else -> return false // SSE 的 event / id / 注释心跳
        }
        if (data.isEmpty()) return false
        if (data == "[DONE]") {
            finished = true
            return true
        }
        val event = parseObject(data) ?: throw ReadingIssue("解卦中断，收到不完整的数据")
        val type = event.str("type")
        if (event.obj("error") != null || event.str("error").isNotBlank() || type == "error") {
            throw ReadingIssue("服务商中断了解卦")
        }
        val choice = event.choice()
        val delta = choice?.obj("delta")
        val message = choice?.obj("message")
        val part = when {
            type == "content_block_delta" -> event.obj("delta")?.str("text")
            message != null -> message.str("content")
            else -> delta?.str("content")
        }
        if (!part.isNullOrEmpty()) {
            text.append(part)
            onText(text.toString())
        }
        val reason = choice?.str("finish_reason").orEmpty()
            .ifEmpty { event.obj("delta")?.str("stop_reason").orEmpty() }
        when (reason) {
            "length", "max_tokens", "model_context_window_exceeded" -> throw ReadingIssue("已达模型输出上限")
            "", "null", "stop", "end_turn", "stop_sequence" -> Unit
            else -> throw ReadingIssue("模型未完整返回断辞")
        }
        finished = type == "message_stop" || reason == "stop" || message != null
        return finished
    }

    fun result(): String {
        if (!finished) throw ReadingIssue("连接提前结束，未收到完整断辞")
        if (text.isBlank()) throw ReadingIssue("模型没有返回正文")
        return text.toString()
    }
}

internal sealed interface TaskReply {
    object Unsupported : TaskReply
    data class Waiting(val id: String) : TaskReply
    data class Complete(val answer: String) : TaskReply
    data class Failed(val reason: String, val partial: String = "") : TaskReply
}

// 服务商返回的编号只允许作为单个路径段使用。即使返回格式异常也不能补发 POST。
private val ticketPattern = Regex("[A-Za-z0-9_-][A-Za-z0-9_.-]{0,255}")
internal fun taskReply(code: Int, raw: String, existingId: String? = null): TaskReply {
    val root = parseObject(raw)
    val id = root?.str("id").orEmpty()
    val status = root?.str("task_status").orEmpty()
    val error = root?.obj("error")
    val message = error?.str("message").orEmpty().lowercase()
    if (existingId == null && id.isEmpty() && status.isEmpty() && root?.choice() == null) {
        // 只在明确拒绝且未受理时切换。限流、超时、鉴权失败、5xx 和缺失任务号都不能重提。
        val unsupported = ("异步" in message && "不支持" in message) ||
            ("async" in message && ("not support" in message || "unsupported" in message))
        if (code == 404 || code == 405 || (code in listOf(400, 422) && unsupported)) {
            return TaskReply.Unsupported
        }
    }
    if (existingId != null && code == 410) return TaskReply.Failed("任务已过期")
    if (code !in 200..299 || root == null || error != null || root.str("error").isNotBlank()) {
        throw ReadingIssue("未能确认任务状态（HTTP $code）")
    }
    if (existingId != null && id.isNotBlank() && id != existingId) throw ReadingIssue("任务编号不符")
    return when (status) {
        "SUCCESS" -> {
            val choice = root.choice()
            val answer = choice?.obj("message")?.str("content").orEmpty()
            if (answer.isBlank() || choice?.str("finish_reason").orEmpty() !in listOf("", "stop")) {
                TaskReply.Failed("模型未完整返回断辞", answer)
            } else TaskReply.Complete(answer)
        }
        "FAIL", "FAILED" -> TaskReply.Failed("服务商未能完成解卦")
        "PROCESSING", "PENDING", "QUEUED", "" -> {
            val ticket = id.ifEmpty { existingId.orEmpty() }
            if (!ticketPattern.matches(ticket) || (status.isEmpty() && id.isEmpty())) {
                throw ReadingIssue("未能确认任务编号")
            }
            TaskReply.Waiting(ticket)
        }
        else -> throw ReadingIssue("未能确认任务状态")
    }
}

internal object ModelRequests {
    lateinit var client: HttpClient

    suspend fun stream(c: LlmCfg, sys: String, user: String, onText: (String) -> Unit): String {
        val ep = endpointOf(c)
        val decoder = AnswerStream(onText)
        return client.preparePost(ep.url) {
            headersOf(c, ep).forEach { (k, v) -> header(k, v) }
            setBody(payloadOf(c, sys, user, stream = true))
        }.execute { response ->
            if (!response.status.isSuccess()) throw ReadingIssue("解卦请求失败（HTTP ${response.status.value}）")
            val channel = response.bodyAsChannel()
            while (true) {
                val line = channel.readUTF8Line() ?: break
                if (decoder.line(line)) break
            }
            decoder.result()
        }
    }

    suspend fun submit(c: LlmCfg, sys: String, user: String): TaskReply = withTimeout(60_000L) {
        require(supportsTaskApi(c))
        val response = client.post("$TASK_BASE/async/chat/completions") {
            headersOf(c, endpointOf(c)).forEach { (k, v) -> header(k, v) }
            setBody(payloadOf(c, sys, user, stream = null))
        }
        taskReply(response.status.value, response.bodyAsText())
    }

    suspend fun poll(c: LlmCfg, ticket: String): TaskReply = withTimeout(30_000L) {
        require(supportsTaskApi(c) && ticketPattern.matches(ticket))
        val response = client.get("$TASK_BASE/async-result/$ticket") {
            header("Authorization", "Bearer " + c.key)
            header("Cache-Control", "no-cache")
        }
        taskReply(response.status.value, response.bodyAsText(), ticket)
    }
}
