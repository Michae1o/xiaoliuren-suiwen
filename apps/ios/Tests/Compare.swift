import Foundation

/// 逐条读 Kotlin 对照程序输出，按原始 UTF-8 比较，失败时仅报告用例和首个差异位置。
@main
enum Compare {
    typealias Engine = JudgeEngine
    static let utc = TimeZone(secondsFromGMT: 0)!
    static let noon = Date(timeIntervalSince1970: 12 * 3600 + 1800)

    static func describe(_ cast: CastResult?) -> String {
        guard let c = cast else { return "-" }
        let lunar = c.lunar.map { [$0.y, $0.m, $0.d, $0.leap].map(String.init).joined(separator: ",") } ?? ""
        return [c.mode, c.steps.map(String.init).joined(separator: ","), String(c.zi),
                c.gi.map(String.init).joined(separator: ","), c.g.joined(separator: ","),
                c.ziName, c.src, lunar].joined(separator: "|")
    }

    static func describeBlock(_ block: JudgeBlock) -> String {
        let items = block.items.flatMap { [$0.lb, $0.tx, $0.src] }
        return ([block.n, block.t, block.d, String(block.disabled)] + items).joined(separator: "\u{1f}")
    }

    static func evaluate(_ kind: String, _ args: String) -> String {
        let a = args.components(separatedBy: " ")
        switch kind {
        case "prompt":
            typealias P = PromptData
            return ([P.sys, P.followHead, P.followLJudge, P.followLDuanci,
                     P.followLAsked, P.followLFirst, P.followLAsk, P.followLRules,
                     P.followQPre, P.followAPre, P.followColon] + P.followRules).joined(separator: "\u{1f}")
        case "clock":
            let date = Date(timeIntervalSince1970: Double(a[1])! * 3600 + Double(a[2])! * 60)
            return describe(Engine.castByClock(date: date, hourCycle: a[0]))
        case "date":
            let parts = args.split(separator: "-").map { Int($0)! }
            return describe(Engine.castByDate(year: parts[0], month: parts[1], day: parts[2], date: noon))
        case "numbers":
            return describe(Engine.castByNums(args.components(separatedBy: ","), zi: 12, date: noon))
        case "manual":
            return describe(Engine.castByClock(date: noon, manualNums: args.components(separatedBy: ","), ziOverride: 1))
        case "category":
            return Engine.autoCat(args)
        case "body":
            let b = Engine.bodyUse(g3: a[0], zi: Int(a[1])!)
            return [b.t, b.jx, b.txt, b.why].joined(separator: "|")
        case "complete": return "OK"
        case "tidy":
            return Engine.tidyDuanci(String(decoding: Data(base64Encoded: args)!, as: UTF8.self))
        case "gBlock":
            let cast = Engine.castByNums(a[0].map(String.init), zi: 1, date: noon)
            let ctx = Engine.buildContext(q: "", bg: "", catKey: "general", cast: cast)
            return describeBlock(Engine.gBlock(ctx))
        case "quick", "blocks", "plain":
            let cast = Engine.castByNums(a[0].map(String.init), zi: Int(a[1])!, date: noon)
            let ctx = Engine.buildContext(q: a[3], bg: "测试背景", catKey: a[2], cast: cast)
            if kind == "quick" { return QuickRead.run(ctx, now: noon) }
            let blocks = Engine.buildBlocks(ctx)
            if kind == "plain" { return Engine.plainAll(ctx, blocks: blocks) }
            return blocks.map(describeBlock).joined(separator: "\u{1e}")
        default: fatalError("未知用例 " + kind)
        }
    }

    static func main() {
        NSTimeZone.default = utc
        var counts: [String: Int] = [:], failures: [String: Int] = [:]
        while let line = readLine() {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            precondition(fields.count == 3)
            let kind = String(fields[0]), args = String(fields[1])
            let expected = Data(base64Encoded: String(fields[2]))!
            let actual = Data(evaluate(kind, args).utf8)
            counts[kind, default: 0] += 1
            if expected != actual {
                failures[kind, default: 0] += 1
                if failures[kind]! <= 4 {
                    let common = zip(expected, actual).prefix { $0 == $1 }.count
                    print("差异", kind, args, "偏移", common, "原版/Swift 字节数", expected.count, actual.count)
                }
            }
        }
        precondition(counts.removeValue(forKey: "complete") == 1, "Kotlin 对照输入截断")
        print("对照", counts.keys.sorted().map { "\($0) \(counts[$0]!)" }.joined(separator: " / "),
              "共", counts.values.reduce(0, +))
        if !failures.isEmpty { print("不一致", failures); exit(1) }
        precondition(counts["quick"] == 9504 && counts["blocks"] == 3240 && counts["clock"] == 5760)
    }
}
