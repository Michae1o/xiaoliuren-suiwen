import Foundation

/// 原 iOS 的四个入口各有独立的数据范围。不要在网络层统一追加历史。
enum ReadingPrompt {
    private static func stripTags(_ value: String) -> String {
        value.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    }

    private static func ruleBlock() -> String {
        let rs = RecStore.loadRules()
        if rs.isEmpty { return "" }
        var lines = [
            "【本门已确认的准则 · 必须遵守】",
            "（这些是卦主本人逐条确认过的修正，来自实断复盘。遇到同类情形按它断，与判据冲突时以它为准。）"
        ]
        for (i, r) in rs.enumerated() {
            let at = r["at"] ?? ""
            let gua = (r["gua"] ?? "").isEmpty ? "" : "，\(r["gua"] ?? "")"
            lines.append("· 第 \(i + 1) 条（\(at)\(gua)）：\(stripTags(r["rule"] ?? ""))")
            let why = stripTags(r["why"] ?? "")
            if !why.isEmpty { lines.append("    依据：\(why)") }
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private static func reviewBlock() -> String {
        let a = RecStore.load().filter { !($0["fb"] ?? "").isEmpty }
        if a.isEmpty { return "" }
        var lines = ["【过往复盘 · 只作校准，不要拿它当规则往新卦上套】"]
        for r in a.suffix(6) {
            let tag = r["fb"] == "错" ? "我上次断错了" : "上次断对了"
            let note = (r["note"] ?? "").isEmpty ? "" : "；实际情况：\(r["note"] ?? "")"
            lines.append("· \(r["t"] ?? "")　\(r["gua"] ?? "")　问「\(r["q"] ?? "")」　→ \(tag)\(note)")
        }
        lines.append("复盘里凡是我上次断错的地方，这次要留意别再犯；但每卦仍以本卦自己的判据为准。")
        lines.append("")
        return lines.joined(separator: "\n")
    }

    static func castAndContextFromRecord(_ rec: RawRec) -> (cast: CastResult, context: JudgeContext)? {
        guard let gua = rec["gua"], !gua.isEmpty else { return nil }
        let seg = gua.components(separatedBy: "　")
        let g = seg[0].components(separatedBy: "·").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let palaces = Array(g.prefix(3))
        let gi = palaces.compactMap { JudgeData.gong.firstIndex(of: $0) }
        let storedHour = seg.dropFirst().first?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hourFromGua = storedHour.flatMap { hour in
            JudgeData.zhi.firstIndex { hour == $0 || hour == $0 + "时" }.map { $0 + 1 }
        }
        guard gi.count == 3, let zi = Int(rec["zi"] ?? "") ?? hourFromGua,
              (1...JudgeData.zhi.count).contains(zi) else { return nil }
        let cast = CastResult(
            steps: [], zi: zi, gi: gi, g: palaces, ziName: JudgeData.zhi[zi - 1],
            mode: "clock", src: rec["src"] ?? "", clock: nil, lunar: nil
        )
        let context = JudgeEngine.buildContext(
            q: rec["q"] ?? "", bg: rec["bg"] ?? "", catKey: rec["catKey"] ?? "general", cast: cast
        )
        return (cast, context)
    }

    static func contextFromRecord(_ rec: RawRec) -> JudgeContext? {
        castAndContextFromRecord(rec)?.context
    }

    static func buildReviewUserPrompt(_ rec: RawRec) -> String {
        var sb = "请在这一卦的体系内复盘：\n\n"
        if let ctx = contextFromRecord(rec) {
            let jt = JudgeEngine.plainAll(ctx, blocks: JudgeEngine.buildBlocks(ctx))
            sb += "【这一卦的判据 · 与解卦时同一份】\n\(jt)\n"
        }
        let duanci = rec["duanci"] ?? ""
        sb += duanci.isEmpty ? "【我当时给的断辞】（未记）\n" : "【我当时给的断辞】\n\(duanci)\n"
        let note = rec["note"] ?? ""
        sb += "【实际结果·卦主确认】\(note.isEmpty ? "（卦主未写实际情况）" : note)\n\n"
        sb += reviewBlock()
        sb += ruleBlock()
        sb += "请按格式复盘。"
        return sb
    }

    // 主断只有本卦材料。只有复盘读取反馈记录，抽屉追问另带明确确认过的准则。
    static func readingPrompt(_ ctx: JudgeContext, blocks: [JudgeBlock]) -> String {
        "请按格式解这一卦：\n\n" + JudgeEngine.plainAll(ctx, blocks: blocks)
    }

    enum FollowSource { case reading, drawer }

    static func buildFollowUserPrompt(judgeText: String, duanci: String, history: [[String]],
                                      ask: String, source: FollowSource) -> String {
        var lines = [PromptData.followHead, ""]
        if !judgeText.isEmpty { lines += [PromptData.followLJudge, judgeText, ""] }
        if !duanci.isEmpty { lines += [PromptData.followLDuanci, duanci] }
        if !duanci.isEmpty || source == .drawer { lines.append("") }
        lines.append(PromptData.followLAsked)
        if history.isEmpty { lines.append(PromptData.followLFirst) }
        for (index, pair) in history.enumerated() where pair.count == 2 {
            let number = String(index + 1) + PromptData.followColon
            lines.append(PromptData.followQPre + number + pair[0])
            lines.append(PromptData.followAPre + number + pair[1])
        }
        lines.append("")
        let prefix = source == .drawer ? ruleBlock() : ""
        lines += [prefix + PromptData.followLAsk, ask, "", PromptData.followLRules]
        lines += PromptData.followRules
        return lines.joined(separator: "\n") + (source == .drawer ? "\n" : "")
    }
}
