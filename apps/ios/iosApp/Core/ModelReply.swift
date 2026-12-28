import Foundation

/// 非流式、流式和模型清单共用错误判断。HTTP 200 也可能是服务商的错误对象。
enum ModelReply {
    static func failure(_ message: String) -> NSError {
        NSError(domain: "XLR.Model", code: -1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    static func requireText(_ text: String) throws -> String {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw failure("模型未返回有效正文，请重试。") }
        return clean
    }

    static func check(_ json: [String: Any]) throws {
        if let error = json["error"], !(error is NSNull) {
            let detail = (error as? [String: Any])?["message"] as? String ?? error as? String
            throw failure(detail ?? "模型服务返回错误。")
        }
        if json["type"] as? String == "error" || json["success"] as? Bool == false {
            throw failure(json["message"] as? String ?? "模型服务返回错误。")
        }
    }

    static func text(in json: [String: Any]) throws -> String {
        try check(json)
        let first = (json["choices"] as? [[String: Any]])?.first
        let delta = first?["delta"] as? [String: Any]
        let message = first?["message"] as? [String: Any]
        if let text = delta?["content"] as? String ?? message?["content"] as? String { return text }
        if let event = json["delta"] as? [String: Any], let text = event["text"] as? String { return text }
        if let content = (message?["content"] ?? json["content"]) as? [[String: Any]] {
            return content.compactMap { $0["text"] as? String }.joined()
        }
        return "" // 流中允许只有角色、心跳或结束原因的帧。
    }

    static func single(_ data: Data) throws -> String {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw failure("模型返回格式无法识别。")
        }
        return try requireText(text(in: json))
    }

    static func modelIDs(_ data: Data) throws -> [String] {
        let root = try JSONSerialization.jsonObject(with: data)
        let object = root as? [String: Any]
        if let object { try check(object) }
        let list: Any = object?["data"] ?? object?["models"] ?? root
        let rows = (list as? [[String: Any]]) ?? (object.map { [$0] } ?? [])
        for field in ["id", "name", "model"] {
            let values = rows.compactMap { ($0[field] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            let ids = Set(values.filter { !$0.isEmpty })
            if !ids.isEmpty { return ids.sorted() }
        }
        if let names = list as? [String] {
            let ids = Set(names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
            if !ids.isEmpty { return ids.sorted() }
        }
        throw failure("清单是空的")
    }

    static func filteredModels(_ models: [String], query: String) -> [String] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let exact = models.contains { $0.lowercased() == query }
        let hits = (query.isEmpty || exact) ? models : models.filter { $0.lowercased().contains(query) }
        return Array((hits.isEmpty ? models : hits).prefix(40))
    }

    static func suggestions(_ raw: String) -> [String] {
        var seen = Set<String>()
        let leaders = CharacterSet(charactersIn: "0123456789.-、·•●▪*①②③（）()[]【】「」\"'“”‘’ ")
        let suffix = CharacterSet(charactersIn: "\"'”’」】 ")
        let lines = raw.replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        return Array(lines.compactMap { line -> String? in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let q = String(trimmed.unicodeScalars.drop(while: { leaders.contains($0) }))
                .trimmingCharacters(in: suffix)
            guard (4...26).contains(q.utf16.count), seen.insert(q).inserted else { return nil }
            return q
        }.prefix(3))
    }

    /// 以 RULE 行之前的文字展示复盘。模型没明确给出准则时绝不把整篇复盘写进准则库。
    static func review(_ raw: String) -> (show: String, why: String, rule: String) {
        var body = raw
        var rule = ""
        if let marker = raw.range(of: #"(?i)(?<![a-z])RULE\s*[:：]"#, options: .regularExpression) {
            body = String(raw[..<marker.lowerBound])
            rule = String(raw[marker.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: .newlines).first ?? ""
        }
        let show = body.components(separatedBy: "\n").map { line -> String in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("【"), let end = trimmed.firstIndex(of: "】") else { return trimmed }
            let rest = trimmed[trimmed.index(after: end)...].trimmingCharacters(in: .whitespaces)
            return String(trimmed[...end]) + (rest.isEmpty ? "" : "\n" + rest)
        }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        var why = ""
        if let head = show.range(of: "【依据】") {
            let rest = show[head.upperBound...]
            let end = rest.range(of: "\n【")?.lowerBound ?? rest.endIndex
            why = rest[..<end].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (show, why, rule)
    }
}
