import Foundation

/* 本机速断（1:1 移植自 shared/commonMain/judge/QuickRead.kt，与桌面/安卓同构同义）。 */

enum QuickRead {
    private static let auspicious: Set<String> = ["大安", "速喜", "小吉"]

    private static func match(_ pattern: String, _ text: String) -> Bool {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return false }
        let r = NSRange(location: 0, length: (text as NSString).length)
        return re.firstMatch(in: text, range: r) != nil
    }

    private static func replace(_ pattern: String, _ text: String, _ with: String = "") -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return text }
        let r = NSRange(location: 0, length: (text as NSString).length)
        return re.stringByReplacingMatches(in: text, range: r, withTemplate: with)
    }

    private static func wxOf(_ g: String) -> String {
        guard let w = JudgeData.G[g]?.wx, !w.isEmpty else { return "" }
        return String(w.prefix(1))
    }

    private static func jxLabel(_ g: String) -> String {
        guard let gg = JudgeData.G[g] else { return g }
        return gg.jx == g ? g : "\(gg.jx) · \(g)"
    }

    private static func cleanLuo(_ raw: String?) -> String {
        var s = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        s = replace("<[^>]+>", s)
        s = replace("^(大吉|中吉|小吉|大凶|中凶|小凶|吉|凶)[，,；;：:]\\s*(但)?", s)
        s = replace("[。；，]+$", s)
        return replace("\\s+", s, " ")
    }

    private static func relToLuo(_ fromG: String, _ toG: String) -> String {
        let wa = wxOf(fromG), wb = wxOf(toG)
        if wa.isEmpty || wb.isEmpty { return "none" }
        if wa == wb { return "same" }
        if JudgeData.SHENG[wa] == wb { return "gen_in" }
        if JudgeData.SHENG[wb] == wa { return "gen_out" }
        if JudgeData.KE[wa] == wb { return "ke_in" }
        if JudgeData.KE[wb] == wa { return "ke_out" }
        return "none"
    }

    private static let defectTrait: [String: String] = [
        "大安": "求稳观望偏过、主动推进不足",
        "留连": "拖延纠缠太久、决断推进不足",
        "速喜": "起势急躁偏冲、后续沉稳不足",
        "赤口": "口舌摩擦或条件卡扣太过",
        "小吉": "枝节走动偏散、聚焦抓手不足",
        "空亡": "实在条件悬虚、落地把握不足"
    ]

    private static let posState: [String: String] = [
        "大安": "稳守原步", "留连": "拖延反复", "速喜": "起势快热",
        "赤口": "摩擦较劲", "小吉": "循序走动", "空亡": "条件悬虚"
    ]

    private static func badClause(_ whereStr: String, _ g: String, _ g3: String, _ rel: String, _ isMarriage: Bool) -> String {
        let wA = wxOf(g), w3 = wxOf(g3)
        if isMarriage && whereStr == "中间" && g == "空亡" {
            return "中间似隔着长辈传话或一重隔断，沟通未落到实处"
        }
        let trait = defectTrait[g] ?? ""
        switch rel {
        case "ke_in": return "\(whereStr)\(g)（\(wA)克\(w3)）制约着结果，\(trait)"
        case "gen_out": return "落点反去顺应配合\(whereStr)\(g)（\(w3)生\(wA)），重心偏到应付这一头，且\(trait)"
        case "same": return "\(whereStr)\(g)与\(g3)同属\(w3)气相牵，\(trait)"
        case "ke_out": return "虽有意主动去推动\(whereStr)\(g)（\(w3)克\(wA)），但\(whereStr)\(trait)"
        case "gen_in":
            if g3 == "赤口" || g3 == "空亡" {
                return "\(whereStr)\(g)（\(wA)生\(w3)）因\(trait)，反把事态推向\(g3)"
            }
            return "\(whereStr)\(g)（\(wA)生\(w3)）虽呈相生助力，但\(whereStr)仍显\(trait)"
        default: return "\(whereStr)\(trait)"
        }
    }

    private static func goodClause(_ whereStr: String, _ g: String, _ g3: String, _ rel: String, _ isMarriage: Bool) -> String {
        let wA = wxOf(g), w3 = wxOf(g3)
        let st = posState[g] ?? g
        if isMarriage && whereStr == "中间" && g == "空亡" {
            return "中间虽似经转介或隔了一层（\(g)），大局仍归顺"
        }
        switch rel {
        case "gen_in": return "\(whereStr)\(g)（\(st)，\(wA)生\(w3)）生入结果、带来助力"
        case "gen_out": return "\(whereStr)\(g)（\(st)）由落点顺势配合（\(w3)生\(wA)）"
        case "same": return "\(whereStr)\(g)与\(g3)同属\(w3)气，步调相协"
        case "ke_out": return "\(whereStr)\(g)虽呈\(st)，落点\(g3)主动去克着推进（\(w3)克\(wA)），主导权在己"
        case "ke_in": return "\(whereStr)\(g)（\(st)，\(wA)克\(w3)）虽在条件上略有制约，结果仍守得住"
        default: return "\(whereStr)呈\(st)之象"
        }
    }

    private static func buildFlow(_ g1: String, _ g2: String, _ g3: String, _ isBad: Bool, _ catKey: String) -> String {
        let r1 = relToLuo(g1, g3), r2 = relToLuo(g2, g3)
        let isM = catKey == "marriage"
        if isBad {
            if r1 == "gen_in" && r2 == "gen_in" && auspicious.contains(g1) && auspicious.contains(g2) {
                return "前因\(g1)、经过\(g2)在关系上虽皆呈生助之势，奈何前两宫改不了落宫定局，落到\(g3)本身还是未齐。"
            }
            let c1 = (r1 == "gen_in" && r2 != "gen_in" && auspicious.contains(g1))
                ? "起头\(g1)（\(posState[g1] ?? "")，\(wxOf(g1))生\(wxOf(g3))）本呈顺势条件"
                : badClause("起头", g1, g3, r1, isM)
            let c2 = (r2 == "gen_in" && r1 != "gen_in" && auspicious.contains(g2))
                ? "中间\(g2)（\(posState[g2] ?? "")，\(wxOf(g2))生\(wxOf(g3))）本有顺进条件"
                : badClause("中间", g2, g3, r2, isM)
            return "从三宫来由看，\(c1)，\(c2)。"
        }
        let c1 = goodClause("起头", g1, g3, r1, isM)
        let c2 = goodClause("中间", g2, g3, r2, isM)
        return "从前后来由看，\(c1)；\(c2)，终究落在\(g3)。"
    }

    private struct AskInfo {
        let isLostWhere, isLostYN, isLostCan: Bool
        let isWeatherCat, isWeatherYN: Bool
        let askQty, isScore, isMoneyNum, isDur: Bool
        let isPoint, hasFixedTime: Bool
        let isPregSex: Bool
        let isSuit, isCome, isBadConcern, isYN: Bool
    }

    private static func parseAsk(_ q: String, _ catKey: String) -> AskInfo {
        let s = q.trimmingCharacters(in: .whitespacesAndNewlines)
        let isLostWhere = catKey == "lost" && match("在哪|哪儿|哪里|何处|丢哪|放哪|什么地方|什么位置", s)
        let isLostYN = catKey == "lost" && !isLostWhere && match("是不是丢|有没有丢|丢没丢|是不是没了|还在不在|真的丢了|丢了吗|丢了没", s)
        let isLostCan = catKey == "lost" && !isLostWhere && !isLostYN

        let isWeatherCat = catKey == "weather" || match("天气|下雨|下雪|晴|刮风|台风|暴雨|气温|冷不冷|热不热", s)
        let isWeatherYN = isWeatherCat && match("会下|会不会下|下不下|能晴|会晴|吗$|嘛$|么$", s) && !match("如何|怎样|怎么样", s)

        let isScore = match("多少分|考多少|考几分|几分|第几名|排第几|名次|排名", s)
        let isMoneyNum = match("多少钱|花多少|赔多少|赚多少|亏多少|值多少|几块钱|几万", s)
        let isDur = match("多久|多长时间|几天|几个月|几年|多少天|几周", s)
        let isCount = match("几岁|几个|多少个|几人|几个人|几次|几号|几点|几日", s)
        let askQty = isScore || isMoneyNum || isDur || isCount

        let isPoint = !askQty && match("什么时候|何时|哪天|哪日|几月|哪一年|哪年|几时", s)
        let hasFixedTime = match("今天|今日|明天|明日|后天|昨晚|今晚|这周|本月|今年|这次|这趟|当下|眼下", s) && !isPoint && !isDur

        let isPregSex = catKey == "preg" && match("男|女|性别|儿子|闺女|女儿|男孩|女孩", s)
        let isSuit = match("适不适合|合不适合|合适吗|匹配吗|配不配", s)
        let isCome = match("会来|还来|不会来|来找|来吗|回来|到不到|几时到", s)
        let isBadConcern = match("要紧|严重|危险|出事|流产|分手|离婚|被骗|亏|赔|输|坏了|后遗症|病变|有没有事|有没有问题|有没有风险|有事吗|麻烦吗", s)

        let isOpen = match("怎么样|怎样|如何|什么心思|怎么看|为何|为什么|在哪|哪里|哪儿|多少|什么时候|多久|猜一个|射覆", s)
        let isYN = !askQty && !isPoint && !isOpen && match("吗|嘛|否|吧|好不好|行不行|能不能|会不会|是不是|有没有|可不可以|成不成|赢不赢|过不过|顺不顺|要紧|严重|危险|合不合|来不来", s)

        return AskInfo(
            isLostWhere: isLostWhere, isLostYN: isLostYN, isLostCan: isLostCan,
            isWeatherCat: isWeatherCat, isWeatherYN: isWeatherYN,
            askQty: askQty, isScore: isScore, isMoneyNum: isMoneyNum, isDur: isDur,
            isPoint: isPoint, hasFixedTime: hasFixedTime,
            isPregSex: isPregSex,
            isSuit: isSuit, isCome: isCome, isBadConcern: isBadConcern, isYN: isYN
        )
    }

    private static let lostPlaceSense: [String: String] = [
        "大安": "稳当台面或常待原处（正东）",
        "留连": "拐角、夹缝或抽屉袋底（东南偏角）",
        "速喜": "明亮显眼或暖源人多处（正南）",
        "赤口": "金属边角、门道窗台或经手交涉处（正西）",
        "小吉": "走动途中、近水或饮食往来处（正北）",
        "空亡": "包袋深层、盒内或视野盲区"
    ]

    private static let lostState: [String: String] = [
        "大安": "物件静在原位未乱动",
        "留连": "物品停搁在角落缝隙里未走远",
        "速喜": "物品落在显眼亮处或曾被人看见",
        "赤口": "物件眼下略带阻隔、一时没声响",
        "小吉": "物品已被人移动或随走动带离开过",
        "空亡": "物件眼下落在盲区暗隙里"
    ]

    private static let lostDirTitle: [String: String] = [
        "大安": "正东", "留连": "东南偏角", "速喜": "正南",
        "赤口": "正西", "小吉": "正北", "空亡": "中暗隐蔽处"
    ]

    private static func handleLost(_ ask: AskInfo, _ g1: String, _ g2: String, _ g3: String) -> String {
        let r1 = relToLuo(g1, g3), r2 = relToLuo(g2, g3)
        let nearHint = (r2 == "ke_out" || r2 == "gen_in" || r2 == "same")
            ? "多半还在家里或熟悉的近处范围，找起来相对顺手"
            : "多半带出了外头或落在隐蔽偏处，翻找会更费周折"
        let p1 = lostPlaceSense[g1] ?? "", p2 = lostPlaceSense[g2] ?? "", st3 = lostState[g3] ?? ""

        if ask.isLostWhere {
            let dir = lostDirTitle[g2] ?? g2
            return "**多在\(dir)一带、偏\(g2)之处**\n\n\(st3)。起初多半掉在\(p1)，随后转向\(p2)，\(nearHint)。"
        }
        if ask.isLostYN {
            let stayed = (g3 == "大安" || g3 == "留连") && (r2 == "gen_in" || r2 == "same" || r2 == "ke_out")
            let gone = (g3 == "空亡" || g3 == "赤口") && (r2 == "gen_out" || r2 == "ke_in" || (r2 == "gen_in" && g3 == "空亡"))
            if stayed {
                return "**多半还没真丢，仍在原处附近**（\(g3)）\n\n起初在\(p1)，中间落到\(p2)，目前呈静滞未散之象。先别当成丢没了，回刚才待过的边角和手边收纳处细摸即有。"
            }
            if gone || g3 == "空亡" || g3 == "赤口" {
                let side = g3 == "空亡" ? "踪迹偏虚、大概率真落失或滑入盲区" : "中间带阻隔或被人动移、一时难见回应"
                return "**倾向已经落失，不在手边原处**（\(g3)）\n\n从\(p1)经\(p2)落到\(g3)，\(side)。不过随身袋包夹层和刚经手的显眼处仍值一翻，翻不到便是丢在外了。"
            }
            let hard = r1 == "ke_in" || r2 == "ke_in" || r1 == "gen_out" || r2 == "gen_out"
            return hard
                ? "**未必丢透，但已被挪动、快找才保得住**（\(g3)）\n\n先落于\(p1)，后转往\(p2)（过程与物件呈克抑或外移之势）。眼下快去沿途翻找打听还有望追回，久拖就易真失。"
                : "**暂不算丢透，找回把握较大**（\(g3)）\n\n起初在\(p1)，后转往\(p2)，\(st3)，\(nearHint)。"
        }
        let isGood = auspicious.contains(g3)
        let head = isGood
            ? (g3 == "小吉" ? "**有望找回，但要费些工夫**（小吉）" : "**有望找回**（\(jxLabel(g3))）")
            : (g3 == "留连" ? "**眼下难立刻见到，尚可再寻**（小凶 · 留连）" : "**找回难度偏大，多半寻不见**（\(jxLabel(g3))）")
        let catTx = cleanLuo(JudgeData.CATS["lost"]?.luo?[g3] ?? JudgeData.G[g3]?.xing)
        let extra = isGood
            ? "起初掉在\(p1)，经过轨迹往\(p2)，\(nearHint)。"
            : "起头在\(p1)、途经\(p2)；" + ((r2 == "gen_in" || r2 == "same") ? "好在内里活动轨迹未彻底散远，抓紧在近处细问细找" : "活动轨迹拉远或过程卡隔偏多，寻回希望低") + "。"
        return "\(head)\n\n\(catTx)。\(extra)"
    }

    private static let weatherHead: [String: String] = [
        "大安": "多半转晴或阴晴相间", "留连": "多云转阴，带雾或细雨", "速喜": "天晴见太阳",
        "赤口": "有急雨或大雨", "小吉": "有雨", "空亡": "阴天少日头"
    ]

    private static let weatherAir: [String: String] = [
        "大安": "云气稳而半晴半阴", "留连": "水汽郁滞散得慢", "速喜": "暖阳燥热易发散",
        "赤口": "冷热急冲酿骤雨", "小吉": "水汽流动偏足", "空亡": "云天暗沉而不透实"
    ]

    private static func weatherRel(_ gA: String, _ gB: String, _ labelA: String, _ labelB: String) -> String {
        let wa = wxOf(gA), wb = wxOf(gB)
        if wa == wb { return "\(labelA)与\(labelB)同属\(wb)气相协" }
        if JudgeData.SHENG[wa] == wb { return "\(labelA)（\(wa)）生起\(labelB)（\(wb)）" }
        if JudgeData.SHENG[wb] == wa { return "\(labelB)（\(wb)）生往\(labelA)（\(wa)）而发散" }
        if JudgeData.KE[wa] == wb { return "\(labelA)（\(wa)）制约\(labelB)（\(wb)）" }
        if JudgeData.KE[wb] == wa { return "\(labelB)（\(wb)）与\(labelA)（\(wa)）相克抵触" }
        return ""
    }

    private static func handleWeather(_ ask: AskInfo, _ q: String, _ g1: String, _ g2: String, _ g3: String) -> String {
        let skyDesc = cleanLuo(JudgeData.CATS["weather"]?.luo?[g3] ?? weatherHead[g3])
        let l1 = weatherRel(g1, g3, "先天气", "落象")
        let l2 = weatherRel(g2, g3, "地面条件", "落象")
        let condBase = "先天气象\(weatherAir[g1] ?? "")，地面温湿\(weatherAir[g2] ?? "")（\(l1)，\(l2)）"
        if ask.isWeatherYN {
            if match("雨|雪|冰雹|雷", q) {
                switch g3 {
                case "赤口": return "**会下，且雨势偏急偏大**（赤口）\n\n正主急雨大雨（春夏防雷、天寒防杂雹），既会降雨，对出行办事也添阻滞。\(condBase)。"
                case "小吉": return "**会有雨，雨势较为平缓**（小吉）\n\n主有雨落下但多不暴烈，外出带伞即安。\(condBase)。"
                case "留连": return "**多半阴湿带细雨或薄雾（寒天夹雪）**（留连）\n\n湿云滞住难散，易飘毛毛雨或湿冷小雪，注意防滑添衣。\(condBase)。"
                case "速喜": return "**多半不会下，天晴见太阳**（速喜）\n\n晴明见日，雨气聚不起来。\(condBase)。"
                case "大安": return "**不易下成雨，多半阴晴转稳**（大安）\n\n云气偏稳或雨止转晴，难见明显降水。\(condBase)。"
                default:     return "**多半只是阴天，真下大雨的可能不高**（空亡）\n\n天色阴沉少太阳，湿气散虚难成实雨；只是天闷略扫兴。\(condBase)。"
                }
            }
            let sunny = g3 == "速喜" || g3 == "大安"
            return "\(sunny ? "**会放晴**" : "**难见大晴天**")（\(weatherHead[g3] ?? g3) · \(g3)）\n\n\(condBase)，终化为\(skyDesc)。"
        }
        return "**\(weatherHead[g3] ?? g3)**（\(g3)）\n\n\(condBase)，最终化为\(skyDesc)。"
    }

    private static let yqPoint: [String: String] = [
        "大安": "寅卯月日或春季",
        "留连": "辰巳或丑辰未戌月日（并留意卯木克应之时）",
        "速喜": "巳午月日或夏季",
        "赤口": "申酉月日或秋季",
        "小吉": "亥子月日或冬季",
        "空亡": "丑寅冬春交接之时（前提先把条件落稳）"
    ]

    private static func handleQuantity(_ ask: AskInfo, _ g1: String, _ g2: String, _ g3: String, _ catKey: String, _ isNight: Bool) -> String {
        guard let gg = JudgeData.G[g3] else { return "" }
        let nums = gg.san
        let isGood = auspicious.contains(g3)
        let flow = buildFlow(g1, g2, g3, !isGood, catKey)

        if ask.isScore {
            let tone: String
            switch g3 {
            case "大安": tone = "发挥稳妥能过线，分数多看 \(nums) 里的数"
            case "留连": tone = "成绩在及格线上下晃荡，数看 \(nums)"
            case "速喜": tone = "发挥敏快、通过把握大，分数可看 \(nums)"
            case "赤口": tone = "分数吃紧防失误过不了线，数落 \(nums)"
            case "小吉": tone = "可望顺过但不算拔尖，数取 \(nums)"
            default:     tone = "容易落空失分、难达预期，数参考 \(nums)"
            }
            let head = isGood ? "**过关可期，数看 \(nums)**" : "**分数偏悬，数看 \(nums)**"
            return "\(head)\n\n先论吉凶趋势：\(tone)。\(flow)"
        }
        if ask.isMoneyNum {
            let tone: String
            switch g3 {
            case "大安": tone = "账面平稳、花用守规矩不过格"
            case "留连": tone = "账款偏慢或花在拖延细项上"
            case "速喜": tone = "来去都快，花得爽快也散得快"
            case "赤口": tone = "须防账目拉扯或额外破费一笔"
            case "小吉": tone = "整体可控、零碎走动开销不断"
            default:     tone = "账目容易落空打水漂，恐不抵预期"
            }
            let head = isGood ? "**花销尚算可控，数落 \(nums)**" : "**这笔账偏卡顿破费，数落 \(nums)**"
            return "\(head)\n\n先看事体：\(tone)。\(flow)数额按实际体量对应 \(nums)（十、百、千等）来估。"
        }
        if ask.isDur {
            if g3 == "空亡" {
                return "**一时难定准期，事恐有落空之虞**（\(jxLabel(g3))）\n\n目前条件悬虚、未见实着，先补缺口再谈日程。\(flow)若勉强推进，期数只作后段参考（\(nums)）。"
            }
            let pace: String
            switch g3 {
            case "大安": pace = "进展稳而偏慢，可按 \(nums) 计期"
            case "留连": pace = "战线容易拖长反复，期数参考 \(nums)\(isNight ? "（夜占仍有改动余量）" : "")"
            case "速喜": pace = "转折快、很快见分晓，宜偏近取 \(nums) 计期"
            case "赤口": pace = "中间易卡顿争执，理顺后再看 \(nums) 为期"
            default:     pace = "渐进见效不猛，期数按 \(nums) 往后顺推"
            }
            let head = isGood ? "**约在 \(nums) 的周期里见着落**（\(jxLabel(g3))）" : "**周期偏拖带波折，数参考 \(nums)**（\(jxLabel(g3))）"
            return "\(head)\n\n\(pace)。\(flow)"
        }
        let catTx = cleanLuo(JudgeData.CATS[catKey]?.luo?[g3] ?? gg.xing)
        let head = isGood ? "**顺向可期，数看 \(nums)**（\(jxLabel(g3))）" : "**偏滞或带波折，数看 \(nums)**（\(jxLabel(g3))）"
        return "\(head)\n\n先定事势：\(catTx)。\(flow)数字可自 \(nums) 中顺实情取用。"
    }

    private static func handleFengshui(_ g1: String, _ g2: String, _ g3: String) -> String {
        let isBad = !auspicious.contains(g3)
        let head: String
        let luoAir: String
        switch g3 {
        case "大安": head = "**宅气安稳平和**（大吉 · 大安）"; luoAir = "门路入气稳顺、家里少无谓风波，只是偏静乏活气"
        case "留连": head = "**宅气滞闷难舒**（小凶 · 留连）"; luoAir = "入气处略显堵滞、拐角易憋闷潮沉，住久人易心累拖沓"
        case "速喜": head = "**采光通透，但气场偏燥**（中吉 · 速喜）"; luoAir = "门庭明朗、采光暖气足，唯火气偏燥，平时言行忌急躁"
        case "赤口": head = "**宅气偏冲，不够聚气安稳**（中凶 · 赤口）"; luoAir = "门路入气带有硬冲之象，外口易见尖角、噪声或路冲，家里亦防口舌损耗"
        case "小吉": head = "**宅气活泛，需防聚财不厚**（小吉）"; luoAir = "宅气带着活泛走动之势、旁助尚可，只是水气溜走快，留财不厚、人偏常往外走"
        default:     head = "**气口偏虚，易散不聚**（大凶 · 空亡）"; luoAir = "入气散虚、门户容易漏气难聚财安神，内里少踏实依靠感"
        }
        let r1 = relToLuo(g1, g3), r2 = relToLuo(g2, g3)
        var segs = ["以\(g1)为向、\(g2)为坐底、\(g3)为入气位"]
        if g1 == g2 { segs.append("向与坐底同宫端正") }
        switch r1 {
        case "ke_in", "ke_out": segs.append("向与入气相克、家里易有口角不和")
        case "gen_out": segs.append("入气生往朝向（气往门外走，不易聚财留气）")
        case "gen_in": segs.append("朝向生入气位、外气明光顺进")
        case "same": segs.append("向与入气同气相顺")
        default: break
        }
        switch r2 {
        case "ke_in": segs.append("坐底克入气、宅居条件略呈制约之态")
        case "gen_out": segs.append("入气生往坐底、气往宅底流散")
        case "gen_in": segs.append("坐底生入气、屋基与门户相顺")
        case "same": segs.append("坐底与门气同气相协")
        case "ke_out": segs.append("入气克坐底、日常略需打理整顺")
        default: break
        }
        let tip = isBad ? "，宜先清理门道滞塞并避开直冲尖角。" : "，守好门路明洁通畅即安。"
        return "\(head)\n\n\(luoAir)。\(segs.joined(separator: "，"))\(tip)"
    }

    private static func handleLaw(_ g1: String, _ g2: String, _ g3: String, _ isNight: Bool) -> String {
        let isBad = !auspicious.contains(g3)
        let head: String, detail: String
        switch g3 {
        case "大安": head = "**有理据可依，赢面偏稳但不快**（大吉 · 大安）"; detail = "结果落在大安，己方理据站得稳、不致吃大亏，只是流程走得慢，重在守实证据。"
        case "留连": head = "**案情拖延拉锯，一时难胜**（小凶 · 留连）"; detail = "手续取证与对方拉扯没完没了，短期拿不下痛快结果\(isNight ? "（夜问更防横生变数）" : "")。"
        case "速喜": head = "**走势利快，抓紧据理有望占先**（中吉 · 速喜）"; detail = "利在证据备齐、果断上庭，趁热能见好音，切忌拖过时机。"
        case "赤口": head = "**交锋激烈易有损耗，很难占全便宜**（中凶 · 赤口）"; detail = "犯官非口舌正冲，双方条款硬顶、缠斗破费重，难讨好。"
        case "小吉": head = "**略向有利处缓走，调解折衷比硬拼稳**（小吉）"; detail = "事向顺处挪动但收获有限，多奔走调处反而容易落袋为安。"
        default:     head = "**诉求容易落空，赢面甚低**（大凶 · 空亡）"; detail = "核心理据难落到实处，防诉求落空或吃暗亏。"
        }
        return "\(head)\n\n\(detail)\(buildFlow(g1, g2, g3, isBad, "law"))"
    }

    private static func handleIntent(_ g1: String, _ g2: String, _ g3: String, _ isNight: Bool) -> String {
        let isBad = !auspicious.contains(g3)
        let head: String, luoTxt: String
        switch g3 {
        case "大安": head = "**心思稳重踏实，但态度偏被动**（大安）"; luoTxt = "对你并不排斥，图的是安稳踏实，只是性格慢热、不太会主动跨大步。"
        case "留连": head = "**还在犹豫观望，拿不定主意**（留连）"; luoTxt = "心里反复权衡、拖着没给准信\(isNight ? "（夜里心思多变，更拿不稳）" : "")，短时间难痛快挑明。"
        case "速喜": head = "**眼下热度高，带着主动好感**（速喜）"; luoTxt = "此刻对你注意集中、话热积极，只是这股热乎劲易散得快，长久还要后看。"
        case "赤口": head = "**心里带着防备火气，略显挑剔**（赤口）"; luoTxt = "心头带气或竖着防线，此时凑近容易呛声拌嘴，先别硬顶。"
        case "小吉": head = "**有点好感与走动意愿，但保留偏多**（小吉）"; luoTxt = "不排斥继续往来接触，但分寸算得稳、不肯轻易一下子交底。"
        default:     head = "**当下心思没落到实处，近乎放空**（空亡）"; luoTxt = "心里其实空着、没怎么往深处打算，眼下别单方面投得太重。"
        }
        return "\(head)\n\n\(luoTxt)\(buildFlow(g1, g2, g3, isBad, "intent"))"
    }

    private static func handleShefu(_ g1: String, _ g2: String, _ g3: String) -> String {
        let material = [
            "大安": "木纸纤维、规整素雅之物（青绿、原木色）",
            "留连": "陶土织布、厚实私藏旧物（暗黄、棕褐色）",
            "速喜": "发光发热、电子文书或亮饰（红暖、鲜艳色）",
            "赤口": "金属石玉、带口器械或硬壳物（白银、冷灰色）",
            "小吉": "盛水器皿、饮品液体或随身小物（黑蓝、深冷色）",
            "空亡": "中空囊袋、盒壳或虚轻隐蔽物（素灰、暗土色）"
        ]
        let use = [
            "大安": "稳置常用或正位护持之物",
            "留连": "收纳、角落搁置或贴身留存之物",
            "速喜": "传讯、照明、发声或文书展示之物",
            "赤口": "开启、切割、卡扣或五金工具类",
            "小吉": "随行携带、盛水饮食或流通用品",
            "空亡": "中空承载、遮盖掩藏之器"
        ]
        let base = g1 == g3 ? "表里材质前后一体偏同类，" : "质地源头略带\(material[g1] ?? "")的影子，"
        return "**物象偏向\(wxOf(g3))性、\(JudgeData.G[g3]?.fw ?? "")方位特征之物**（\(g3)）\n\n外观呈现倾向\(material[g3] ?? "")。\(base)平时多作「\(use[g2] ?? "")」之用，可按材质与用途交集来收窄范围。"
    }

    private static func handlePreg(_ ask: AskInfo, _ g1: String, _ g2: String, _ g3: String) -> String {
        if ask.isPregSex {
            let boy = g3 == "大安" || g3 == "小吉" || g3 == "空亡"
            let head = boy ? "**偏向男孩**（\(g3)）" : "**偏向女孩**（\(g3)）"
            let bad = !auspicious.contains(g3)
            let care = bad ? "平素多留心安心调养与按时产检。" : "目前胎气与大局大致平稳，温和保养即好。"
            let sexNote = boy ? "偏阳丁，男孩倾向高" : "偏阴秀，女孩倾向高"
            return "\(head)\n\n按六宫阴阳归属，\(g3)\(sexNote)。\(care)\(buildFlow(g1, g2, g3, bad, "preg"))"
        }
        let r1 = relToLuo(g1, g3)
        if g3 == "大安" && (g1 == "小吉" || g1 == "速喜") && r1 == "gen_in" {
            return "**已有受孕之喜，且胎象安稳**（大安）\n\n单看大安似未动，但起因\(g1)动气直接生入大安，正是动而生孕、平安着床之兆。\(buildFlow(g1, g2, g3, false, "preg"))"
        }
        let hasPreg = g3 == "留连" || g3 == "速喜" || g3 == "小吉"
        let head = hasPreg ? "**偏向有孕**（\(g3)）" : "**目前偏向未孕**（\(g3)）"
        let luoTxt = cleanLuo(JudgeData.CATS["preg"]?.luo?[g3] ?? JudgeData.G[g3]?.xing)
        return "\(head)\n\n\(luoTxt)。\(buildFlow(g1, g2, g3, !hasPreg, "preg"))"
    }

    private static func handleTravel(_ ask: AskInfo, _ g1: String, _ g2: String, _ g3: String, _ isNight: Bool) -> String {
        let isBad = !auspicious.contains(g3)
        if ask.isCome {
            let h: String, desc: String
            switch g3 {
            case "大安": h = "**人还没动身，但有来的希望**（大安）"; desc = "对方还在原地没走动，打个电话催一声多半就会启程。"
            case "留连": h = "**多半要拖延晚到**（留连）"; desc = "半路或手头事绊住了脚步\(isNight ? "（夜占更有改期之变）" : "")，一时按点到不了。"
            case "速喜": h = "**很快就要到了**（速喜）"; desc = "人已起行且消息近了，催问一句马上就能碰面。"
            case "赤口": h = "**多半不想来或来不成**（赤口）"; desc = "心里有抵触或半道遇阻隔口角，此刻盼不到人来。"
            case "小吉": h = "**已经在路上了**（小吉）"; desc = "虽然一路步子慢、略费周折，人是顺顺当当赶过来的。"
            default:     h = "**不会来了，大概率落空**（空亡）"; desc = "这趟行程多半取消或未起行，别在原地干等。"
            }
            return "\(h)\n\n\(desc)\(buildFlow(g1, g2, g3, isBad, "travel"))"
        }
        let tHead: String
        switch g3 {
        case "大安": tHead = "**身未动，暂时不太顺启程**（大吉 · 大安）"
        case "留连": tHead = "**途中易延误滞留，行期生变**（小凶 · 留连）"
        case "速喜": tHead = "**起行迅捷顺畅，宜早定早走**（中吉 · 速喜）"
        case "赤口": tHead = "**出行防磕碰意外与路途口角**（中凶 · 赤口）"
        case "小吉": tHead = "**可以成行，平顺略费脚力**（小吉）"
        default:     tHead = "**行程易落空改期，一时走不成**（大凶 · 空亡）"
        }
        let catTx = cleanLuo(JudgeData.CATS["travel"]?.luo?[g3] ?? JudgeData.G[g3]?.xing)
        return "\(tHead)\n\n\(catTx)。\(buildFlow(g1, g2, g3, isBad, "travel"))"
    }

    private static func handleGeneralCat(_ ask: AskInfo, _ q: String, _ g1: String, _ g2: String, _ g3: String, _ catKey: String, _ isNight: Bool) -> String {
        guard let gg = JudgeData.G[g3] else { return "" }
        let isGood = auspicious.contains(g3)
        let catTx = cleanLuo(JudgeData.CATS[catKey]?.luo?[g3] ?? gg.xing)

        if catKey == "marriage" && ask.isCome {
            let h: String, desc: String
            switch g3 {
            case "大安": h = "**暂不会主动过来，但还没绝来意**（大吉 · 大安）"; desc = "对方稳在原处未动，你先轻轻递个话往往能催动。"
            case "留连": h = "**还在犹豫拉扯，一时难干脆来找你**（小凶 · 留连）"; desc = "心里纠结反复、拖着未定\(isNight ? "（夜占尤多摇摆）" : "")。"
            case "速喜": h = "**很快会主动来找你**（中吉 · 速喜）"; desc = "念头起得热快，顺势接着别拖凉了。"
            case "赤口": h = "**多半不会主动来找你**（中凶 · 赤口）"; desc = "心里憋着火气或别扭劲，硬碰还容易吵僵。"
            case "小吉": h = "**会慢慢主动走动联系**（小吉）"; desc = "心里有点意思但步伐稳小，顺着接应能越走越近。"
            default:     h = "**大概率不会再主动来了**（大凶 · 空亡）"; desc = "这头联系已显得悬空，早作安排别空等。"
            }
            return "\(h)\n\n\(desc)\(buildFlow(g1, g2, g3, !isGood, catKey))"
        }
        if ask.isSuit {
            let h: String, desc: String
            switch g3 {
            case "大安": h = "**适合，安稳踏实**（大吉 · 大安）"; desc = "相处或处境心里有底，虽欠点波澜刺激，长久是相宜的。"
            case "留连": h = "**当下不太适合，纠葛偏多**（小凶 · 留连）"; desc = "现实或心结还缠着，勉强凑一块容易反复烦心。"
            case "速喜": h = "**当下合拍投缘，适合尝试**（中吉 · 速喜）"; desc = "眼下气味相投、互动爽快，长远相处再落到日常稳住。"
            case "赤口": h = "**目前不太适合，容易硬碰生隙**（中凶 · 赤口）"; desc = "棱角与脾气易冲撞，走近反倒累心伤和气。"
            case "小吉": h = "**大体合适，需要多些磨合**（小吉）"; desc = "底色向好，只是步子慢，彼此多付出几分就能顺起来。"
            default:     h = "**眼下并不适合，心里难落实**（大凶 · 空亡）"; desc = "条件悬着没着落，硬合难以长久。"
            }
            return "\(h)\n\n\(desc)\(buildFlow(g1, g2, g3, !isGood, catKey))"
        }

        let illOrigin: String
        if catKey == "ill" {
            switch g1 {
            case "大安": illOrigin = "病源多涉积劳或肝木筋骨失养，"
            case "留连": illOrigin = "病源多偏脾胃滞积或缠绵旧症，"
            case "速喜": illOrigin = "起头多带虚火炎症或心血急热，"
            case "赤口": illOrigin = "起头多涉外伤痛点或金石阻闭，"
            case "小吉": illOrigin = "起头多与受寒湿气或外感奔波相关，"
            case "空亡": illOrigin = "起头常见气虚痰滞或心神郁结，"
            default:     illOrigin = ""
            }
        } else { illOrigin = "" }

        if catKey == "ill" && g3 == "空亡" {
            return "**若有实病则险象重，查无实症或属虚惊**（大凶 · 空亡）\n\n\(illOrigin)\(catTx)。\(buildFlow(g1, g2, g3, true, catKey))"
        }
        if catKey == "work" && g3 == "大安" && match("面试|求职|找工作|入职|转正", q) {
            return "**有望稳妥通过，但流程偏慢**（大吉 · 大安）\n\n结果安稳占吉，只是大安性静步缓，通知与手续急不来。\(buildFlow(g1, g2, g3, false, catKey))"
        }
        if catKey == "gamble" {
            let head: String
            switch g3 {
            case "大安": head = "**手气平稳，略赢即收**（大吉 · 大安）"
            case "留连": head = "**局势胶着，平局微输**（小凶 · 留连）"
            case "速喜": head = "**短玩可赢，切忌贪久**（中吉 · 速喜）"
            case "赤口": head = "**防大输破财，趁早收手**（中凶 · 赤口）"
            case "小吉": head = "**慢进微赢，忌重注久坐**（小吉）"
            default:     head = "**多半落空大输或白忙一场**（大凶 · 空亡）"
            }
            return "\(head)\n\n\(catTx)。\(buildFlow(g1, g2, g3, !isGood, catKey))"
        }

        let head: String
        if ask.isYN {
            if ask.isBadConcern {
                if isGood {
                    let safe: String
                    switch catKey {
                    case "ill": safe = g3 == "小吉" ? "不算急重，但不可轻视" : "不大要紧，可保平安"
                    case "marriage": safe = "不至于散局，关系还稳"
                    case "money": safe = "不至于真亏，尚有余地"
                    case "exam": safe = "不必太慌，过关有望"
                    default: safe = "不大要紧，险情可控"
                    }
                    head = "**\(safe)**（\(jxLabel(g3))）"
                } else {
                    let risk: String
                    switch catKey {
                    case "ill": risk = g3 == "留连" ? "不算急危，但拖延缠人须早治" : "确实不能轻视，隐患偏重"
                    case "marriage": risk = g3 == "赤口" ? "防口角闹僵，确实有风险" : "问题悬着未解，风险较高"
                    case "money": risk = g3 == "赤口" ? "防真破财惹纠纷，得当心" : "确实有亏损落空之险"
                    default: risk = "确实存在阻滞风险，需要留意"
                    }
                    head = "**\(risk)**（\(jxLabel(g3))）"
                }
            } else {
                let verb: String
                if q.contains("过") { verb = isGood ? "能过" : "较悬，难过" }
                else if q.contains("赢") { verb = isGood ? "赢面大" : "赢面小" }
                else if q.contains("成") { verb = isGood ? "可成" : "眼下难成" }
                else if q.contains("顺") { verb = isGood ? "顺畅向好" : "阻滞偏多" }
                else if q.contains("合") { verb = isGood ? "合适可处" : "暂不太合" }
                else if q.contains("行") { verb = isGood ? "可以成行" : "暂不太行" }
                else if q.contains("可") { verb = isGood ? "可以" : "暂不建议" }
                else if q.contains("会") { verb = isGood ? "会往好里走" : "多半难如愿" }
                else { verb = isGood ? "可成向好" : "眼下偏悬难成" }
                let caveat = (g3 == "留连" && isNight) ? "夜占留连仍有变数" : jxLabel(g3)
                head = "**\(verb)**（\(caveat)）"
            }
        } else {
            let brief: String
            switch g3 {
            case "大安": brief = "稳妥安顺，宜守当下"
            case "留连": brief = "拖延卡顿，一时难定"
            case "速喜": brief = "来得迅快，宜早落定"
            case "赤口": brief = "多阻隔口舌，防破损"
            case "小吉": brief = "缓步向好，须多出力"
            default:     brief = "容易落空，暂难落地"
            }
            head = "**\(brief)**（\(jxLabel(g3))）"
        }

        let nightNote = (g3 == "留连" && isNight) ? "夜占留连仍有变数。" : ""
        return "\(head)\n\n\(illOrigin)\(catTx)。\(nightNote)\(buildFlow(g1, g2, g3, !isGood, catKey))"
    }

    static func run(_ ctx: JudgeContext, now: Date = Date()) -> String {
        guard JudgeData.G[ctx.g3] != nil else { return "" }
        let q = ctx.q.trimmingCharacters(in: .whitespacesAndNewlines)
        let catKey = (!ctx.catKey.isEmpty && JudgeData.CATS[ctx.catKey] != nil) ? ctx.catKey : JudgeEngine.autoCat(q)
        let g1 = ctx.g1.isEmpty ? "大安" : ctx.g1
        let g2 = ctx.g2.isEmpty ? "大安" : ctx.g2
        let g3 = ctx.g3
        let hour = Calendar.current.component(.hour, from: now)
        let isNight = ctx.zi > 0 ? (ctx.zi >= 11 || ctx.zi <= 2) : (hour >= 19 || hour < 5)

        let ask = parseAsk(q, catKey)
        var res: String
        if catKey == "lost" { res = handleLost(ask, g1, g2, g3) }
        else if ask.isWeatherCat { res = handleWeather(ask, q, g1, g2, g3) }
        else if ask.askQty { res = handleQuantity(ask, g1, g2, g3, catKey, isNight) }
        else if catKey == "fengshui" { res = handleFengshui(g1, g2, g3) }
        else if catKey == "law" { res = handleLaw(g1, g2, g3, isNight) }
        else if catKey == "intent" { res = handleIntent(g1, g2, g3, isNight) }
        else if catKey == "shefu" { res = handleShefu(g1, g2, g3) }
        else if catKey == "preg" { res = handlePreg(ask, g1, g2, g3) }
        else if catKey == "travel" { res = handleTravel(ask, g1, g2, g3, isNight) }
        else { res = handleGeneralCat(ask, q, g1, g2, g3, catKey, isNight) }

        if ask.isPoint && !ask.hasFixedTime && catKey != "lost" && !ask.isWeatherCat {
            let isBad = !auspicious.contains(g3)
            if g3 == "空亡" {
                res += "\n\n眼下条件未落稳，硬定日期前先补实缺口；若论节候参考\(yqPoint[g3] ?? "")。"
            } else if isBad && match("好|转|解决|出院|结束|离|恢复", q) {
                res += "\n\n转机多留意\(yqPoint[g3] ?? "")，或生入落宫的月日时。"
            } else {
                res += "\n\n时机重点看\(yqPoint[g3] ?? "")。"
            }
        }
        return res
    }
}
