import Foundation

/// SSE can end at EOF without an error. A partial paragraph must never replace the saved answer.
struct ReadingStream {
    private(set) var text = ""
    private(set) var finished = false

    mutating func consume(_ line: String) throws {
        let raw = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload: String
        if raw.hasPrefix("data:") {
            payload = raw.dropFirst(5).trimmingCharacters(in: .whitespaces)
        } else if raw.hasPrefix("{") {
            payload = raw
        } else {
            return
        }
        guard !payload.isEmpty else { return }
        if payload == "[DONE]" { finished = true; return }
        guard let event = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] else {
            throw ModelReply.failure("连接中断，收到不完整的断辞。")
        }
        text += try ModelReply.text(in: event)
        let choice = (event["choices"] as? [[String: Any]])?.first
        let delta = event["delta"] as? [String: Any]
        let type = event["type"] as? String
        let reason = choice?["finish_reason"] as? String ?? delta?["stop_reason"] as? String ?? ""
        switch reason {
        case "", "stop", "end_turn", "stop_sequence": break
        case "length", "max_tokens", "model_context_window_exceeded":
            throw ModelReply.failure("已达模型输出上限。")
        default:
            throw ModelReply.failure("模型未完整返回断辞。")
        }
        finished = type == "message_stop" || reason == "stop" ||
            choice?["message"] != nil || (type == "message" && event["content"] != nil)
    }

    func result() throws -> String {
        guard finished else { throw ModelReply.failure("连接提前结束，未收到完整断辞。") }
        return try ModelReply.requireText(text)
    }
}

enum ReadingTaskReply: Equatable {
    case unsupported, waiting(String), complete(String), failed(String, partial: String)

    static func validTicket(_ id: String) -> Bool {
        id.range(of: "^[A-Za-z0-9_-][A-Za-z0-9_.-]{0,255}$", options: .regularExpression) ==
            id.startIndex..<id.endIndex && !id.isEmpty
    }

    static func parse(status code: Int, data: Data, ticket: String? = nil) throws -> Self {
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let id = json["id"] as? String ?? ""
        let status = json["task_status"] as? String ?? ""
        let choice = (json["choices"] as? [[String: Any]])?.first
        if ticket == nil, id.isEmpty, status.isEmpty, choice == nil {
            let error = json["error"] as? [String: Any]
            let message = (error?["message"] as? String ?? "").lowercased()
            let unsupported = (message.contains("异步") && message.contains("不支持")) ||
                (message.contains("async") && (message.contains("not support") || message.contains("unsupported")))
            if code == 404 || code == 405 || ([400, 422].contains(code) && unsupported) { return .unsupported }
        }
        if ticket != nil && code == 410 { return .failed("任务已过期。", partial: "") }
        guard (200...299).contains(code), !json.isEmpty else {
            throw ModelReply.failure("未能确认任务状态（HTTP \(code)）。")
        }
        try ModelReply.check(json)
        if let ticket, !id.isEmpty, id != ticket { throw ModelReply.failure("模型返回的任务编号不符。") }
        switch status {
        case "SUCCESS":
            let answer = try ModelReply.text(in: json)
            let reason = choice?["finish_reason"] as? String ?? ""
            guard !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, ["", "stop"].contains(reason) else {
                return .failed("模型未完整返回断辞。", partial: answer)
            }
            return .complete(answer)
        case "FAIL", "FAILED":
            return .failed("服务商未能完成解卦。", partial: "")
        case "PROCESSING", "PENDING", "QUEUED", "":
            let next = id.isEmpty ? ticket ?? "" : id
            guard validTicket(next), !status.isEmpty || !id.isEmpty else {
                throw ModelReply.failure("未能确认任务编号。")
            }
            return .waiting(next)
        default:
            throw ModelReply.failure("未能确认任务状态。")
        }
    }
}
