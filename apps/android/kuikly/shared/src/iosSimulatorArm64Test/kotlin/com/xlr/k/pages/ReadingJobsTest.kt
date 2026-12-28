package com.xlr.k.pages

import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.MockRequestHandler
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpStatusCode
import io.ktor.utils.io.ByteChannel
import io.ktor.utils.io.writeStringUtf8
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import kotlinx.coroutines.withTimeout
import kotlin.coroutines.ContinuationInterceptor
import kotlin.test.*

@OptIn(ExperimentalCoroutinesApi::class)
class ReadingJobsTest {
    private val zhipu = LlmCfg(base = "https://open.bigmodel.cn/api/paas/v4", model = "unknown-model", key = "test-only")
    private val first = """data: {"choices":[{"delta":{"content": "甲"}}]}"""
    private val second = """data: {"choices":[{"delta":{"content":"乙"}}]}"""
    private val accepted = """{"id":"job_1","task_status":"PROCESSING"}"""
    private val success = """{"id":"job_1","task_status":"SUCCESS","choices":[{"message":{"content":"原卦结果"}}]}"""
    private val states = mutableListOf<String>()

    private fun exercise(
        cfg: LlmCfg,
        response: MockRequestHandler,
        check: suspend (String) -> Unit,
    ) = runBlocking {
        Dispatchers.setMain(coroutineContext[ContinuationInterceptor] as CoroutineDispatcher)
        val memory = mutableMapOf<String, String>()
        Platform.get = { memory[it] }
        Platform.put = { k, v -> memory[k] = v }
        Platform.remove = { memory.remove(it) }
        LlmStore.save(cfg)
        val id = RecStore.add("原卦", "", "大安 · 速喜 · 空亡", "", "general", "", 1)
        RecStore.updateDuanci(id, "速断", false)
        Session.recId = id
        Session.askPending = false
        Session.modelDone = false
        Session.followReady = false
        ModelRequests.client = HttpClient(MockEngine) { engine { addHandler(response) } }
        ReadingJobs.onState = { _, phase -> states += phase }
        try {
            withTimeout(8_000) { check(id) }
        } finally {
            ReadingJobs.expire(id)
            ReadingJobs.onState = null
            ModelRequests.client.close()
            Platform.get = null
            Platform.put = null
            Platform.remove = null
            Dispatchers.resetMain()
        }
    }

    private suspend fun until(done: () -> Boolean) {
        while (!done()) delay(5)
    }

    @Test fun doneSignalAndNonemptyTextRequired() {
        val stream = AnswerStream {}
        stream.line(": keepalive")
        stream.line("""data: {"choices":[{"delta":{"reasoning_content":"省略"}}]}""")
        stream.line(first)
        assertFailsWith<ReadingIssue> { stream.result() }
        stream.line("data: [DONE]")
        assertEquals("甲", stream.result())
        val empty = AnswerStream {}
        empty.line("data: [DONE]")
        assertFailsWith<ReadingIssue> { empty.result() }
        val cut = AnswerStream {}
        assertFailsWith<ReadingIssue> { cut.line("""data: {"choices":[{"finish_reason":"length"}]}""") }
        assertFailsWith<ReadingIssue> { cut.line("""data: {"error":{"message":"failed"}}""") }
        val anth = AnswerStream {}
        anth.line("""data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"丙"}}""")
        anth.line("""data: {"type":"message_stop"}""")
        assertEquals("丙", anth.result())
    }

    @Test fun selectsByEndpointAndNeverByModel() {
        assertTrue(supportsTaskApi(zhipu))
        assertFalse(supportsTaskApi(zhipu.copy(wire = "proxy")))
        assertFalse(supportsTaskApi(zhipu.copy(base = zhipu.base + "/custom")))
        assertFalse("stream" in payloadOf(zhipu, "", "", stream = null))
        assertEquals(TaskReply.Unsupported, taskReply(405, ""))
        assertFailsWith<ReadingIssue> { taskReply(404, "", existingId = "job") }
        assertFailsWith<ReadingIssue> { taskReply(200, """{"task_status":"PROCESSING"}""") }
        assertFailsWith<ReadingIssue> { taskReply(200, """{"id":"../other"}""") }
        assertFailsWith<ReadingIssue> { taskReply(200, success, existingId = "other") }
    }

    @Test fun truncatedStreamNeverReplacesOriginal() = exercise(zhipu.copy(preferAsync = false), {
        respond("$first\n$second\n")
    }) { id ->
        ReadingJobs.start(id, "sys", "user")
        until { "interrupted" in states }
        assertEquals("速断", RecStore.duanciOf(id))
        assertFalse(RecStore.isModelAnswered(id))
        assertFalse(Session.followReady)
        assertEquals("甲乙", ReadingDraft.load(id)?.text)
        assertTrue("甲乙" in drawerJson())
        assertFalse("甲乙" in RecStore.exportCasesText())
        RecStore.wipeCases()
        until { ReadingDraft.load(id) == null }
    }

    @Test fun expirationFlushesLatestTextAndAllowsManualRetry() {
        val wire = ByteChannel(autoFlush = true)
        var posts = 0
        exercise(zhipu.copy(base = "https://custom.invalid"), {
            if (++posts == 1) respond(wire) else respond("$second\ndata: [DONE]\n")
        }) { id ->
            ReadingJobs.start(id, "sys", "user")
            wire.writeStringUtf8("$first\n")
            until { "writing" in states }
            wire.writeStringUtf8("$second\n")
            until {
                ReadingJobs.checkpoint()
                ReadingDraft.load(id)?.text == "甲乙"
            }
            ReadingJobs.expire(id)
            assertEquals("甲乙", ReadingDraft.load(id)?.text)
            assertFalse(Session.askBusy)
            ReadingJobs.resumePending()
            assertEquals(1, posts)
            ReadingJobs.start(id, "sys", "user")
            until { "completed" in states }
            assertEquals("乙", RecStore.duanciOf(id))
            assertNull(ReadingDraft.load(id))
            assertEquals(2, posts)
        }
    }

    @Test fun interruptedSubmissionIsNeverReplayed() {
        var posts = 0
        exercise(zhipu, {
            posts++
            respond("", HttpStatusCode.GatewayTimeout)
        }) { id ->
            ReadingJobs.start(id, "sys", "user")
            until { "interrupted" in states }
            ReadingJobs.resumePending()
            assertEquals(1, posts)
            assertFalse(RecStore.isModelAnswered(id))
        }
    }

    @Test fun explicitRejectionFallsBackOnce() {
        val paths = mutableListOf<String>()
        exercise(zhipu, { req ->
            paths += req.url.encodedPath
            if (paths.size == 1) respond("", HttpStatusCode.MethodNotAllowed)
            else respond("$first\ndata: [DONE]\n")
        }) { id ->
            ReadingJobs.start(id, "sys", "user")
            until { "completed" in states }
            assertEquals(listOf("/api/paas/v4/async/chat/completions", "/api/paas/v4/chat/completions"), paths)
            assertTrue(Session.followReady)
            assertEquals("甲", RecStore.duanciOf(id))
        }
    }

    @Test fun expireAndResumeOnlyQueriesOriginalTicket() {
        val paths = mutableListOf<String>()
        exercise(zhipu, { req ->
            paths += req.url.encodedPath
            respond(if (paths.size == 1) accepted else success)
        }) { id ->
            ReadingJobs.start(id, "sys", "user")
            ReadingJobs.start(id, "sys", "user")
            until { "submitted" in states }
            ReadingJobs.expire(id)
            assertEquals("job_1", ReadingDraft.load(id)?.ticket)
            assertFalse("job_1" in drawerJson())
            assertFalse("job_1" in RecStore.exportCasesText())
            Session.recId = "other"
            Session.askAnswer = "新卦"
            ReadingJobs.resumePending()
            ReadingJobs.resumePending()
            until { "completed" in states }
            assertEquals(listOf("/api/paas/v4/async/chat/completions", "/api/paas/v4/async-result/job_1"), paths)
            assertEquals("新卦", Session.askAnswer)
            assertEquals("原卦结果", RecStore.duanciOf(id))
            assertNull(ReadingDraft.load(id))
        }
    }

    @Test fun deletionStopsQueriesAndPurgeRemovesDraft() {
        var calls = 0
        exercise(zhipu, {
            calls++
            respond(accepted)
        }) { id ->
            ReadingJobs.start(id, "sys", "user")
            until { "submitted" in states }
            RecStore.del(id)
            until { "dismissed" in states }
            assertFalse(RecStore.updateDuanci(id, "迟到的结果", model = true))
            ReadingJobs.resumePending()
            delay(10)
            assertEquals(1, calls)
            assertEquals("速断", RecStore.duanciOf(id))
            RecStore.purge(id)
            until { ReadingDraft.load(id) == null }
        }
    }

    @Test fun queryFailureAndProviderChangeNeverSubmitAgain() {
        val paths = mutableListOf<String>()
        exercise(zhipu, { req ->
            paths += req.url.encodedPath
            if (paths.size == 1) respond("", HttpStatusCode.ServiceUnavailable)
            else respond(success)
        }) { id ->
            ReadingDraft(ticket = "job_1", model = "earlier").save(id)
            ReadingJobs.resumePending()
            until { "waiting" in states }
            assertEquals("job_1", ReadingDraft.load(id)?.ticket)
            LlmStore.save(zhipu.copy(base = "https://custom.invalid"))
            ReadingJobs.resumePending()
            delay(10)
            assertEquals(1, paths.size)
            LlmStore.save(zhipu)
            ReadingJobs.query(id)
            until { "completed" in states }
            assertEquals(List(2) { "/api/paas/v4/async-result/job_1" }, paths)
            assertEquals("原卦结果", RecStore.duanciOf(id))
            assertEquals("earlier", Session.askModelLabel)
        }
    }

    @Test fun incompleteAsyncResultIsOnlyADraft() = exercise(zhipu, {
        respond("""{"id":"job_1","task_status":"SUCCESS","choices":[{"finish_reason":"length","message":{"content":"原卦结果"}}]}""")
    }) { id ->
        ReadingDraft(ticket = "job_1").save(id)
        ReadingJobs.query(id)
        until { "interrupted" in states }
        assertEquals("原卦结果", ReadingDraft.load(id)?.text)
        assertTrue(ReadingDraft.load(id)?.ticket.isNullOrEmpty())
        assertFalse(RecStore.isModelAnswered(id))
        assertEquals("速断", RecStore.duanciOf(id))
    }
}
