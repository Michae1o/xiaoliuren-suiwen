import Foundation

/// 卦例本与准则库（纯 Swift，键名与 JSON 结构 100% 兼容早期版本 `xlr-cases` / `xlr-rules`）。
typealias RawRec = [String: String]

enum RecStore {
    private static let casesKey = "xlr-cases"
    private static let rulesKey = "xlr-rules"
    private static let threadSepPair = "\u{001E}"
    private static let threadSepRow = "\u{001F}"

    static func stamp(_ date: Date = Date()) -> String {
        let cal = Calendar.current
        let y = cal.component(.year, from: date)
        let m = cal.component(.month, from: date)
        let d = cal.component(.day, from: date)
        let h = cal.component(.hour, from: date)
        let min = cal.component(.minute, from: date)
        return String(format: "%04d-%02d-%02d %02d:%02d", y, m, d, h, min)
    }

    static func parseRows(_ raw: String?) -> [RawRec] {
        guard let raw, !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return arr.map { obj in
            var row: RawRec = [:]
            for (k, v) in obj {
                if let s = v as? String { row[k] = s }
                else if let n = v as? NSNumber { row[k] = n.stringValue }
            }
            return row
        }
    }

    static func dumpRows(_ rows: [RawRec]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: rows, options: []),
              let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }

    /// 只复用当前原文的解码结果。导入、重置或外部改写后按字节失效。
    /// 数组和字典是值类型，编辑副本不修改已读快照。系统内存紧张时可自动回收。
    final class Snapshot {
        fileprivate let bytes: Data
        let rows: [RawRec]

        fileprivate init(_ text: String, rows: [RawRec]) {
            self.bytes = Data(text.utf8)
            self.rows = rows
        }
    }

    private static let snapshots = NSCache<NSString, Snapshot>()

    private static func read(_ key: String) -> Snapshot {
        let text = KVStore.get(key) ?? ""
        if let old = snapshots.object(forKey: key as NSString), old.bytes == Data(text.utf8) {
            return old
        }
        let updated = Snapshot(text, rows: parseRows(text))
        snapshots.setObject(updated, forKey: key as NSString)
        return updated
    }

    private static func write(_ rows: [RawRec], to key: String) {
        let text = dumpRows(rows)
        KVStore.put(key, text)
        snapshots.setObject(Snapshot(text, rows: text == "[]" ? [] : rows), forKey: key as NSString)
    }

    static func casesSnapshot() -> Snapshot { read(casesKey) }
    static func rulesSnapshot() -> Snapshot { read(rulesKey) }

    // MARK: - 卦例

    static func loadRaw() -> [RawRec] {
        casesSnapshot().rows
    }

    static func load() -> [RawRec] {
        loadRaw().filter { ($0["deleted"] ?? "").isEmpty }
    }

    static func loadDeleted() -> [RawRec] {
        loadRaw().filter { !($0["deleted"] ?? "").isEmpty }
    }

    static func save(_ rows: [RawRec]) {
        write(rows, to: casesKey)
    }

    @discardableResult
    static func add(q: String, bg: String, gua: String, cat: String, catKey: String, src: String, zi: Int, quick: String = "") -> String {
        let id = "c\(Int64(Date().timeIntervalSince1970 * 1000))"
        var a = loadRaw()
        a.append([
            "id": id, "t": stamp(), "q": q, "bg": bg, "gua": gua,
            "cat": cat, "catKey": catKey, "zi": "\(zi)", "src": src,
            "duanci": quick, "ans": "", "fb": "", "note": "",
            "rv": "", "rvWhy": "", "rvAt": "", "rvRule": "", "rvErr": "", "thread": ""
        ])
        save(a)
        return id
    }

    static func record(id: String) -> RawRec? {
        guard !id.isEmpty else { return nil }
        return loadRaw().first { $0["id"] == id }
    }

    static func updateDuanci(id: String, text: String, model: Bool) {
        guard !id.isEmpty else { return }
        var a = loadRaw()
        for i in a.indices where a[i]["id"] == id {
            a[i]["duanci"] = text
            if model { a[i]["ans"] = "model" }
            save(a)
            return
        }
    }

    static func setFb(id: String, fb: String) {
        var a = loadRaw()
        for i in a.indices where a[i]["id"] == id {
            a[i]["fb"] = (a[i]["fb"] == fb) ? "" : fb
            if a[i]["fb"] != "错" {
                a[i]["rv"] = ""
                a[i]["rvWhy"] = ""
                a[i]["rvRule"] = ""
                a[i]["rvErr"] = ""
            }
        }
        save(a)
    }

    static func setNote(id: String, note: String) {
        var a = loadRaw()
        for i in a.indices where a[i]["id"] == id {
            a[i]["note"] = note
        }
        save(a)
    }

    static func setRv(id: String, text: String, why: String, rule: String) {
        var a = loadRaw()
        for i in a.indices where a[i]["id"] == id {
            a[i]["rv"] = text
            a[i]["rvWhy"] = why
            a[i]["rvRule"] = rule
            a[i]["rvErr"] = ""
            a[i]["rvAt"] = stamp()
        }
        save(a)
    }

    static func setRvErr(id: String, err: String) {
        var a = loadRaw()
        for i in a.indices where a[i]["id"] == id {
            a[i]["rvErr"] = err
        }
        save(a)
    }

    static func dropRv(id: String) {
        var a = loadRaw()
        for i in a.indices where a[i]["id"] == id {
            a[i]["rv"] = ""
            a[i]["rvWhy"] = ""
            a[i]["rvRule"] = ""
            a[i]["rvErr"] = ""
        }
        save(a)
    }

    // MARK: - 追问线程编码/解码（兼容扁平表）

    static func decodeThread(_ raw: String?) -> [[String]] {
        guard let raw, !raw.isEmpty else { return [] }
        if raw.contains("\u{1}") {
            let values = raw.components(separatedBy: "\u{1}")
            return stride(from: 0, to: values.count - 1, by: 2).map { [values[$0], values[$0 + 1]] }
        }
        if raw.hasPrefix("["), let data = raw.data(using: .utf8),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String]] {
            return arr.filter { $0.count == 2 }
        }
        return raw.components(separatedBy: threadSepRow).compactMap { row in
            let parts = row.components(separatedBy: threadSepPair)
            guard !parts.isEmpty, !parts[0].isEmpty else { return nil }
            return parts.count > 1 ? [parts[0], parts[1]] : [parts[0], ""]
        }
    }

    static func encodeThread(_ items: [[String]]) -> String {
        // 原 iOS 以 U+0001 连续分隔问答。保留旧纯 Swift 构建写出的 JSON 解码路径。
        items.filter { $0.count == 2 }.flatMap { $0 }
            .map { $0.replacingOccurrences(of: "\u{1}", with: "") }.joined(separator: "\u{1}")
    }

    static func appendThread(id: String, q: String, a answer: String) {
        guard !id.isEmpty, !q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        var rows = loadRaw()
        for i in rows.indices where rows[i]["id"] == id {
            var th = decodeThread(rows[i]["thread"])
            th.append([q, answer])
            rows[i]["thread"] = encodeThread(th)
            save(rows)
            return
        }
    }

    // MARK: - 软删除 / 回收站

    static func del(id: String) {
        var a = loadRaw()
        let now = "\(Int64(Date().timeIntervalSince1970 * 1000))"
        for i in a.indices where a[i]["id"] == id { a[i]["deleted"] = now }
        save(a)
    }

    static func delMany(ids: Set<String>) {
        guard !ids.isEmpty else { return }
        var a = loadRaw()
        let now = "\(Int64(Date().timeIntervalSince1970 * 1000))"
        var changed = false
        for i in a.indices {
            if let id = a[i]["id"], ids.contains(id), (a[i]["deleted"] ?? "").isEmpty {
                a[i]["deleted"] = now
                changed = true
            }
        }
        if changed { save(a) }
    }

    static func restore(id: String) {
        var a = loadRaw()
        for i in a.indices where a[i]["id"] == id { a[i].removeValue(forKey: "deleted") }
        save(a)
    }

    static func restoreAll() {
        var rows = loadRaw()
        var changed = false
        for i in rows.indices where rows[i]["id"] != nil && !(rows[i]["deleted"] ?? "").isEmpty {
            rows[i].removeValue(forKey: "deleted")
            changed = true
        }
        if changed { save(rows) }
    }

    static func purge(id: String) {
        ReadingDraft.remove(id)
        save(loadRaw().filter { $0["id"] != id })
    }

    static func purgeAllDeleted() {
        for row in loadDeleted() {
            if let id = row["id"] { ReadingDraft.remove(id) }
        }
        save(loadRaw().filter { ($0["deleted"] ?? "").isEmpty })
    }

    static func clearAll() {
        var a = loadRaw()
        let now = "\(Int64(Date().timeIntervalSince1970 * 1000))"
        for i in a.indices where (a[i]["deleted"] ?? "").isEmpty { a[i]["deleted"] = now }
        save(a)
    }

    static func wipeCases() {
        for row in loadRaw() {
            if let id = row["id"] { ReadingDraft.remove(id) }
        }
        save([])
    }

    // MARK: - 准则库

    static func loadRules() -> [RawRec] {
        rulesSnapshot().rows
    }

    static func saveRules(_ rows: [RawRec]) {
        write(rows, to: rulesKey)
    }

    @discardableResult
    static func addRule(from rec: RawRec, rule: String, why: String) -> Int {
        var a = loadRules()
        a.append([
            "id": "r\(Int64(Date().timeIntervalSince1970 * 1000))",
            "at": stamp(),
            "from": rec["id"] ?? "",
            "gua": rec["gua"] ?? "",
            "q": rec["q"] ?? "",
            "rule": rule,
            "why": why
        ])
        saveRules(a)
        return a.count
    }

    static func delRule(id: String) {
        saveRules(loadRules().filter { $0["id"] != id })
    }

    static func clearRules() {
        saveRules([])
    }

    // MARK: - 导入 / 导出

    static func exportCasesText() -> String { dumpRows(loadRaw()) }
    static func exportRulesText() -> String { dumpRows(loadRules()) }

    static func mergeCases(_ incoming: [RawRec]) -> Int {
        var cur = loadRaw()
        var seen = Set(cur.compactMap { $0["id"] })
        var added = 0
        for var r in incoming {
            let id = r["id"] ?? ""
            if !id.isEmpty && seen.contains(id) { continue }
            if id.isEmpty { r["id"] = "c\(Int64(Date().timeIntervalSince1970 * 1000))_\(added)" }
            seen.insert(r["id"] ?? "")
            cur.append(r)
            added += 1
        }
        if added > 0 {
            cur.sort { ($0["t"] ?? "") < ($1["t"] ?? "") }
            save(cur)
        }
        return added
    }

    static func mergeRules(_ incoming: [RawRec]) -> Int {
        var cur = loadRules()
        var seen = Set(cur.compactMap { $0["id"] })
        var added = 0
        for var r in incoming {
            let id = r["id"] ?? ""
            if !id.isEmpty && seen.contains(id) { continue }
            if id.isEmpty { r["id"] = "r\(Int64(Date().timeIntervalSince1970 * 1000))_\(added)" }
            seen.insert(r["id"] ?? "")
            cur.append(r)
            added += 1
        }
        if added > 0 {
            cur.sort { ($0["at"] ?? "") < ($1["at"] ?? "") }
            saveRules(cur)
        }
        return added
    }

    static func importBackup(_ data: Data) throws -> (cases: Int, rules: Int) {
        let obj = try JSONSerialization.jsonObject(with: data)
        let rows: [[String: Any]]
        if let all = obj as? [[String: Any]] {
            rows = all
        } else if let backup = obj as? [String: Any], backup["cases"] != nil || backup["rules"] != nil {
            rows = (backup["cases"] as? [[String: Any]] ?? []) + (backup["rules"] as? [[String: Any]] ?? [])
        } else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let flat = parseRows(String(decoding: try JSONSerialization.data(withJSONObject: rows), as: UTF8.self))
        let cases = flat.filter { ($0["rule"] ?? "").isEmpty && ($0["q"] != nil || $0["gua"] != nil) }
        let rules = flat.filter { !($0["rule"] ?? "").isEmpty }
        return (mergeCases(cases), mergeRules(rules))
    }
}
