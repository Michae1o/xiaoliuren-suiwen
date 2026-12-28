import Foundation

extension JudgeEngine {
    private static var palaces: [String: JudgeGong] { JudgeData.G }
    private static var SHENG: [String: String] { JudgeData.SHENG }
    private static var KE: [String: String] { JudgeData.KE }
    private static var ZWX: [String] { JudgeData.zwx }
    private static var GUA_XIANG: [String: String] { JudgeData.GUA_XIANG }

    private static func wx(_ g: String) -> String { palaces[g]!.wx }

    private static func keGongOf(_ g: String) -> String? {
        JudgeData.gong.last { KE[wx(g)] == wx($0) }
    }

    static func extrasOf(_ catKey: String, _ c: JudgeContext) -> [BlockItem] {
        switch catKey {
            case "marriage": return extraMarriage(c)
            case "preg": return extraPreg(c)
            case "money": return extraMoney(c)
            case "work": return extraWork(c)
            case "ill": return extraIll(c)
            case "lost": return extraLost(c)
            case "travel": return extraTravel(c)
            case "law": return extraLaw(c)
            case "exam": return extraExam(c)
            case "weather": return extraWeather(c)
            case "fengshui": return extraFengshui(c)
            case "intent": return extraIntent(c)
            case "shefu": return extraShefu(c)
            case "gamble": return extraGamble(c)
            default: return extraGeneral(c)
        }
    }

    /* ---------- 婚：有婚未婚看天·人两宫 ---------- */
    private static func extraMarriage(_ c: JudgeContext) -> [BlockItem] {
        var out: [BlockItem] = []
        let same = c.g1 == c.g3
        let tianShengRen = SHENG[wx(c.g1)] == wx(c.g3)
        let xiangKe = KE[wx(c.g1)] == wx(c.g3) || KE[wx(c.g3)] == wx(c.g1)
        let verdict: String
        if same {
            verdict = "天宫与人宫同卦 ⇒ <b>很大程度是已婚</b>。"
        } else if tianShengRen {
            verdict = "天宫生人宫（\(c.g1)生\(c.g3)）⇒ <b>很大程度是已婚</b>。"
        } else if xiangKe {
            verdict = "天宫与人宫相克 ⇒ <b>未婚</b>。"
        } else {
            verdict = "天宫与人宫既不同卦、也不构成生或克，需回到落宫与三宫细看。"
        }
        out.append(BlockItem("已婚未婚", verdict + " 判据是「有婚未婚看天人两宫，如果显示已婚，再看地宫」。", "05 · 一"))

        let di: String
        switch c.g2 {
        case "大安": di = "身未动——单身。"
        case "留连": di = "表示同居过、订婚过又分手了。"
        case "赤口": di = "离婚之后的状态。"
        case "空亡": di = "守寡之意。<em>⚠ 老师明确警告：还得看卦主信息等情况，千万别乱说</em>——十几岁女孩地宫空亡就断守寡，「要被人打的」。"
        case "速喜": di = "热络、还在往来之中。"
        default: di = "暧昧、藕断丝连。"
        }
        out.append(BlockItem("地宫", "地宫 \(c.g2)（\(palaces[c.g2]!.jx)）＝\(di)", "05 · 一"))

        out.append(BlockItem("对方", "对方的信息靠<b>转太极点</b>取：女问对象取官鬼（克我者），男问对象取妻财（我克者）。<em>未婚时未必如此</em>；且取用要看「当年出现的关系」——现知的男友不一定是官鬼。", "05 · 一"))
        out.append(BlockItem("喜忌", "「何时出现看留连」；「生你的就是喜欢你的」；「你喜欢的难成，但会有喜欢你的」（028 行895、902、858）。", "05 · 一"))
        out.append(BlockItem("变数", "感情卦里留连与空亡都要留活口；小吉主暧昧，注意第三方介入。", "05 · 一"))
        out.append(BlockItem("婚期应期", "婚期以落宫六神四季定大区间；留连定阻隔年数，后一宫速喜克留连定成婚年数，数字配对递进（留连278小吉538），以年份地支五行钉死年份，从本年推起。", "05 · 一"))
        out.append(BlockItem("案例004", "<b>女问复合</b>（大安·速喜·留连，亥时）：女问与前男友能否复合。断法：「留连看结果」⇒已分手；「土外为吉，也就是说还有希望」「克外即为主动」，体克用主动争取仍有希望。应验：现状全对，趋势未记。技法标签：『留连看结果』『土外为吉克外主动』『体用生克』。", "07 · 一（004）"))
        return out
    }

    /* ---------- 孕：性别 / 双胎 / 天数 / 受孕应期 ---------- */
    private static func extraPreg(_ c: JudgeContext) -> [BlockItem] {
        var out: [BlockItem] = []
        out.append(BlockItem("性别", "六宫属性断男女：<b>大安 · 小吉 · 空亡 ＝ 男孩；留连 · 速喜 · 赤口 ＝ 女孩</b>。其中空亡、赤口、速喜恒定；大安、留连、小吉随因素变。", "05 · 二"))
        let twins = c.g1 == "空亡" && c.g2 == "空亡" && c.g3 == "空亡"
        let dragon = c.g1 == "空亡" && c.g2 == "赤口" && c.g3 == "空亡"
        if twins { out.append(BlockItem("双胎", "<b>空亡 · 空亡 · 空亡 ＝ 双胞胎（男）</b>。", "05 · 二")) }
        if dragon { out.append(BlockItem("双胎", "<b>空亡 · 赤口 · 空亡 ＝ 龙凤胎</b>——「龙凤胎必须是女的在中间，在前后都不算」。", "05 · 二")) }
        out.append(BlockItem("天数", "孕天数：用<b>大安取数</b>＝已孕天数，<b>小吉取数</b>＝发生关系之日，两者结合。", "05 · 二"))
        out.append(BlockItem("受孕应期", "受孕看生克发动：天时生人宫为受孕发动之时，体用相克防滑胎流产；分娩月令以落宫与五行生旺递进。", "05 · 二"))
        out.append(BlockItem("案例028", "<b>男问女友怀孕否</b>（小吉·留连·大安，酉时）：男问女友怀孕否。断法：「只从大安看，身未动，主不孕」／「从三宫看，有孕」；落宫为主；体用「用克体，指之后发展，可能会流产，打掉等」。应验：试纸一条线；老师「没怀孕的可能性就更大一点」，无终局反馈。技法标签：『落宫为主三宫为辅』『体用断后续发展』。", "07 · 二（028）"))
        out.append(BlockItem("存疑", "<em>老师自陈：「我没有这方面的很多案例，我只告诉大家理论，但我不保证这样的方法一定的准确率高」「仅供大家参考」。</em>", "05 · 二"))
        return out
    }

    /* ---------- 财：取角色 / 财库 / 组合 / 应期 ---------- */
    private static func extraMoney(_ c: JudgeContext) -> [BlockItem] {
        var out: [BlockItem] = []
        out.append(BlockItem("取角色", "取五行定角色：<b>木为项目、金为投资、资金是水（以小吉宫断投资金额）</b>。项目属金而投资属木 → 看土，以生项目为主。", "05 · 五"))
        let lg = wx(c.g3)
        let di = wx(c.g2)
        let rel: String
        if lg == di {
            rel = "落宫与地宫同五行——财库关系平顺，无明显消耗，也无明显进项。"
        } else if SHENG[lg] == di {
            rel = "落宫生地宫 ＝ <b>财在消耗</b>（泄出去）。"
        } else if SHENG[di] == lg {
            rel = "地宫生落宫 ＝ 有进项、财往你这边来。"
        } else if KE[lg] == di {
            rel = "落宫克地宫 ＝ 克出为收入，主动去拿才有。"
        } else {
            rel = "地宫克落宫 ＝ 财上有压力、被压着。"
        }
        out.append(BlockItem("财库", "落宫 \(c.g3)（\(lg)）与地宫 \(c.g2)（\(di)）：\(rel)", "05 · 五"))
        let tian = wx(c.g1)
        let ren = wx(c.g3)
        var l2: [String] = []
        if KE[ren] == di { l2.append("人克地 ＝ 该岗位／该处挣不到钱") }
        if KE[tian] == di && KE[ren] == di { l2.append("天与人同克地 ＝ 租金高、招人难") }
        if SHENG[ren] == di { l2.append("人泄于地 ＝ 吃力耗时") }
        if !l2.isEmpty { out.append(BlockItem("组合", l2.joined(separator: "；") + "。", "05 · 五")) }
        out.append(BlockItem("合作", "特别规则：<b>凡合作之事，遇比肩都为助</b>——但仍要看是不是「形合意不合」。", "05 · 五"))
        out.append(BlockItem("还债应期", "还债进财以体用生克看迟速，落宫生财库为财在消耗；还款以日辰相克相生定日，长远看流年地支生扶。", "05 · 五"))
        out.append(BlockItem("案例005", "<b>男测财运</b>（空亡·留连·速喜，亥时）：问总体财运。断法：空亡＝福德宫、留连＝田宅宫；父母有德无财、家有不动产；落宫生财库＝财在耗散；巳月比助，总体尚旺。应验：卦主未在，无反馈。技法标签：『三宫财运链』『落宫生财库主耗散』。", "07 · 五（005）"))
        return out
    }

    /* ---------- 工作：行业 / 多选项 / 应期 ---------- */
    private static func extraWork(_ c: JudgeContext) -> [BlockItem] {
        var out: [BlockItem] = []
        let keGong = keGongOf(c.g3)
        out.append(BlockItem("行业", "行业属性由「<b>落宫所克之宫</b>」定——「开店为赚钱，赚钱看妻财」：落宫 \(c.g3)（\(wx(c.g3))）克 \(keGong ?? "—")（\(keGong.map(wx) ?? "—")）⇒ 行业属性偏\(keGong.map(wx) ?? "—")性。", "05 · 四"))
        out.append(BlockItem("多选项", "多选项比较四法：① <b>类象法</b>——哪个选项属\(c.g3)；② <b>方位法</b>——\(c.g3)＝\(palaces[c.g3]!.fw)；③ <b>性质类别法</b>——哪个类别有五行去生\(c.g3)；④ <b>分类分析</b>——赤口→升职、留连→赚钱、小吉／水→轻松＋贵人运、大安／木→综合＋人脉成长。", "05 · 四"))
        out.append(BlockItem("变动应期", "变动应期看体用生旺与时辰推进，冲克之期防阻隔，生扶之日见动静；求职面试以速喜为快。", "05 · 四"))
        out.append(BlockItem("案例008", "<b>竹清问工作</b>（赤口·大安·空亡，亥时）：问工作动向。断法：空亡断现在还没有工作；转大安天时赤口克大安＝尚无工作或工作不顺；地利比肩＝工作在本地的企事业单位；赤口克大安最快今年秋天。应验：卦主紧跟在断「工作在本地的企事业单位」之后反馈「准！」（仅确认该条，余未记反馈）。技法标签：『转大安看工作』『天时克宫求职不顺』『地利比肩本地企事业』。", "07 · 四（008）"))
        return out
    }
    /* ---------- 病：三宫分工 / 关键 / 病源 / 八卦 / 应期 ---------- */
    private static func extraIll(_ c: JudgeContext) -> [BlockItem] {
        var out: [BlockItem] = []
        out.append(BlockItem("三宫分工", "天宫＝得病<b>起因</b>（你为\(c.g1)）；地宫＝<b>病灶与危重</b>（\(c.g2)）；人宫＝<b>病人自身与结果</b>（\(c.g3)）。", "05 · 三"))
        let move = (c.g3 == "小吉" || c.g3 == "速喜")
        out.append(BlockItem("关键", "<b>人宫要动，人要动才吉</b>——「送医院则吉，不送医院则亡」。本卦人宫为 \(c.g3)（\(palaces[c.g3]!.act)）" +
            (move ? "，属「动」的一侧，宜尽快就医、宜有行动。" : "，不是「动」的一侧——<em>务必主动就医，不要等</em>。") +
            " 动则有贵人（好医生）。", "05 · 三"))
        out.append(BlockItem("病源病位", "天时为病源（速喜为炎症急起、赤口为呼吸道与结节肿瘤、留连为慢性缠绵），地宫为病灶危重，人宫为病人自身与结果。", "05 · 三"))
        out.append(BlockItem("观八卦", "若要断病位／病象，看八卦取象：" +
            (!c.gua.isEmpty ? "本卦具象为 <b>\(c.gua)</b>——\(GUA_XIANG[c.gua] ?? "")。" : "可在左侧勾选「附带八卦具象」后一并看。"), "05 · 三"))
        out.append(BlockItem("应期", "以落宫数取日：\(c.g3) 取 \(palaces[c.g3]!.ying)；配五行克／泄与当日干支，取最符合的一日，<b>从卜卦日起算</b>。", "05 · 三"))
        out.append(BlockItem("案例025", "<b>孙问爷爷急病</b>（速喜·空亡·小吉，酉时）：孙问爷爷急病。断法：「动则吉、不动则死」；「赶紧把你爷爷送医院吧！现在送还来得及」。应验：家属未送医，老人亡故。技法标签：『动则吉不动则死』『空亡死地定位』。", "07 · 三（025）"))
        out.append(BlockItem("禁区", "<em>本页不替代医疗意见。断病只为提示方向，请以医生诊断为准。</em>", "免责声明"))
        return out
    }

    /* ---------- 失物：要不要找 / 方位 / 场所 / 时辰 ---------- */
    private static func extraLost(_ c: JudgeContext) -> [BlockItem] {
        var out: [BlockItem] = []
        let lg = wx(c.g3)
        let zi = ZWX[c.zi - 1]
        let rel: String
        if SHENG[lg] == zi {
            rel = "体生用——为耗，越拖越不利，但现在动手还来得及。"
        } else if SHENG[zi] == lg {
            rel = "用生体——有外力帮忙，别人可能替你找到。"
        } else if KE[lg] == zi {
            rel = "体克用——<b>主动找很可能找到</b>，不要拖。"
        } else if KE[zi] == lg {
            rel = "用克体——找起来费劲、阻力大。"
        } else {
            rel = "比和——看落宫数字与方位。"
        }
        out.append(BlockItem("要不要找", "体用决定要不要主动找：\(rel)", "05 · 九"))
        let keGong = keGongOf(c.g3)
        out.append(BlockItem("方位", "方位以<b>卦主现住址</b>为中心，按「宫—所克—方位」取：落宫 \(c.g3)（\(lg)）克 \(keGong ?? "—") ⇒ 往<b>\(keGong.flatMap { palaces[$0]?.fw } ?? "—")</b>方向找。", "05 · 九"))
        out.append(BlockItem("遗失场所", "天宫定遗失地点线索，地宫看还在不在原处（留连在原地、空亡落地入角落、小吉被移动），人宫看能否找回及作为；体用看要不要主动找。", "05 · 九"))
        out.append(BlockItem("寻获时辰", "寻获时辰落在生我之时（如酉时丢、次日巳午火生体之时找到）；配生克与时辰定迟速。", "05 · 九"))
        out.append(BlockItem("案例009", "<b>支票丢失能否找回</b>（空亡·留连·小吉，戌时）：寻找遗忘的支票。断法：落宫小吉＝有希望；天时空亡＝丢在某地落地；地盘留连＝仍在原处；用克体＝他人捡到送回；「去问问家居店」。应验：次日巳时于宜家寻得，店员代管待领。技法标签：『落宫小吉有希望』『空亡落地留连原处』『用克体他人送回』。", "07 · 九（009）"))
        return out
    }

    /* ---------- 出行：归期 / 倾向 / 动静分工 / 应期 ---------- */
    private static func extraTravel(_ c: JudgeContext) -> [BlockItem] {
        var out: [BlockItem] = []
        out.append(BlockItem("归期", "<em>行人「何时归／在何方」的具体取数与方位规则，本批材料未给出——这里不编。</em>能给的只有落宫性质（上表）。", "05 · 八"))
        let lu = (c.g3 == "小吉" || c.g3 == "速喜" || c.g3 == "大安")
        out.append(BlockItem("倾向", lu ? "落宫为 \(c.g3)——偏「会来／在路上」的一侧，催一下比干等好。" : "落宫为 \(c.g3)——偏「不来／拖延／有变」的一侧，宜主动确认。", "05 · 八"))
        out.append(BlockItem("动静分工", "大安身未动催则来，速喜马上到，小吉在路上，留连拖延耽搁，赤口防车祸意外或来不成，空亡不来。天宫看出发地，地宫看途经环境，落宫看目的地与结果。", "05 · 八"))
        out.append(BlockItem("时段应期", "归期迟速量化材料未写；速喜马上到，大安催后到，赤口不来或来不成，空亡不会来（023）。", "05 · 八"))
        out.append(BlockItem("案例022", "<b>赴约</b>（大安·留连·小吉）：问此人能否准时赴约。断法：「小吉落宫，正在路上了」「其它一律不看」。应验：材料未写。技法标签：『出行单看落宫』『小吉主在途』。", "07 · 八（022）"))
        return out
    }

    /* ---------- 官司：真伪 / 格局 / 注意 / 主客 / 取保 / 应期 ---------- */
    private static func extraLaw(_ c: JudgeContext) -> [BlockItem] {
        var out: [BlockItem] = []
        if c.g1 == "赤口" {
            out.append(BlockItem("真伪", "天宫赤口 ＝ <b>谎言、骗子之象</b>（案例口径：「赤口为天时＝谎言骗子」）。", "05 · 七"))
        }
        if wx(c.g1) != wx(c.g3) && KE[wx(c.g1)] == wx(c.g2) {
            out.append(BlockItem("格局", "天盘／地盘皆克人盘 ⇒ <b>已失天时地利</b>，处境被动。", "05 · 七"))
        }
        if c.g3 == "大安" {
            out.append(BlockItem("注意", "大安虽吉，但「身未动」＝<b>财不动</b>——若涉及钱款，别指望自己会动。（案例中老师据此警告「别再打款」。）", "05 · 七"))
        }
        out.append(BlockItem("涉案主客", "赤口主官非争讼，天宫赤口为谎言骗子；牢狱取保按神煞转勾陈（空亡宫），看天克人或人克天定顺逆；原告被告看主客生克。", "05 · 七"))
        out.append(BlockItem("取保", "看押类问题可按<b>神煞</b>定位：牢狱之象取勾陈（空亡宫），据此转太极后看天克人／人克天定顺逆。", "05 · 七"))
        out.append(BlockItem("诉讼应期", "诉讼进程看体用生克，取保时辰应时而变（如申时问转酉时，取新时干支为体用，031 行86–87）。", "05 · 七"))
        out.append(BlockItem("案例031", "<b>借钱未还被举报</b>（大安·留连·赤口·申→大安·留连·空亡·酉）：借钱未还被举报问能否取保。断法：赤口官非→转勾陈空亡（牢狱）；建议请派出所所长/有头脸的人出面保人。应验：已取保候审。技法标签：『赤口转勾陈空亡』『转太极找保人』『换酉时为体用』。", "07 · 七（031）"))
        return out
    }

    /* ---------- 考试：输赢 / 主客 / 提问 / 大数 / 名次 ---------- */
    private static func extraExam(_ c: JudgeContext) -> [BlockItem] {
        var out: [BlockItem] = []
        let ji = [c.g1, c.g2, c.g3].filter { ["大安", "速喜", "小吉"].contains($0) }.count
        let verdict: String
        if ji == 3 {
            verdict = "<b>三吉卦——赢／过</b>。"
        } else if ji == 0 {
            verdict = "<b>三凶卦——输／不过</b>。"
        } else {
            verdict = "三宫吉凶混杂（吉宫 \(ji) 个）——不是干净的输赢局，要落到落宫与体用上看。"
        }
        out.append(BlockItem("输赢", verdict + " 比分「<b>以落宫数字为总分</b>」，再看体用生克所消耗。", "05 · 六"))
        out.append(BlockItem("主客考官", "三吉卦赢、三凶卦输，留连有平局可能；比赛先定主客（主办方排位／提问者喜好）；考官看天时，考场看地利。", "05 · 六"))
        out.append(BlockItem("提问", "提问的取向会影响结果：「我这次考试能通过吗」与「我这次考试不能通过吧」，同样得赤口，结果不一样。问「能过吗」比问「不能过吧」正。", "05 · 六"))
        out.append(BlockItem("大数", "预测大数（如金牌数）：<b>大事以事件起始时的农历取卦</b>；取数时「排位数不先取、先取尾数」，并按阴阳日取阴数／阳数。", "05 · 六"))
        out.append(BlockItem("名次比分", "比分以落宫数字为基准结合生克损耗增减，名次分数按落宫阴阳数字取数。", "05 · 六"))
        out.append(BlockItem("案例010", "<b>伦敦奥运中国金牌数</b>（空亡·速喜·小吉，寅时）：预测伦敦奥运中国金牌数。断法：落宫小吉取数，尾 8 阴偶、首 3 失利取小、5 被克化 ⇒ 38。应验：实得 38 金；师称「丝毫不差」。技法标签：『重大赛事大数预测』『落宫取数加减权衡』。", "07 · 六（010）"))
        return out
    }

    /* ---------- 天气：怎么读 / 三宫定位 / 时间轴 / 应期 / 组合 / 风向 ---------- */
    private static func extraWeather(_ c: JudgeContext) -> [BlockItem] {
        var out: [BlockItem] = []
        out.append(BlockItem("怎么读", "<b>以天为体看天气、以人为体看吉凶</b>。天气卦先辨问法：问「会不会下雨／下雪」是把天气绑成吉凶题（077），正问是「天气如何」；还要回到起卦源头——他为什么问、盼不盼这场天气（南方人想见雪／北方人怕误车，读法不同）。", "05 · 十（077）"))
        out.append(BlockItem("三宫定位", "<b>先定落宫，再反推天地</b>：落宫＝天气的体现（结果）；回头推天宫＝气／先天条件、地宫＝地理环境与当地气温——<b>天地是形成落宫这场天气的条件</b>，不是落宫之前的气候变化。⛔ 不许拿天宫先定天气。", "05 · 十（077）"))
        out.append(BlockItem("时间轴", "三宫顺序＝天气推进顺序（原则）。<b>生者动缓会延误、克者立竿见影</b>；具体落在哪个时辰，要按这一卦的日干支与落宫的生克自己推。⛔ 015 那串「戌时雨…卯时大晴」是那一卦（赤口·大安·速喜，甲子日）的结论，不是模板。", "05 · 十（015／077）"))
        out.append(BlockItem("应期两路", "问「什么时候下」：① 落宫本身代表「正在下」⇒ <b>生出的那段时间就是开始</b>（火生土＝午巳起）；② 落宫代表「将下未下」⇒ <b>等它走完、土生金时才下</b>，取金时。", "05 · 十（077）"))
        out.append(BlockItem("温度", "温度要结合当地实际气温（北方零下就别报 36 度）；宫数只作量级参考。015 的 36／29 度是甲子日那一卦的取数，不是通式。", "05 · 十（015／077）"))
        let combo = c.g1 + "＋" + c.g2
        let sp = [
            "留连＋留连": "雾",
            "留连＋空亡": "霜",
            "赤口＋空亡": "雪（积雪）",
            "赤口＋留连": "小雪／雨夹雪",
            "赤口＋赤口": "雹",
        ][combo]
        if let sp { out.append(BlockItem("组合", "天宫＋地宫为 <b>\(combo)</b> ⇒ <b>\(sp)</b>。", "05 · 十")) }
        out.append(BlockItem("格局", "先合大格局：<b>年 → 季 → 月 → 日</b>，由大往小虑；且<b>地区不能太广</b>，只按当地情况说。", "05 · 十（015）"))
        out.append(BlockItem("风向", "风向：<b>天宫为风起向、地宫为风去向、人宫为偏向</b>。本卦起＝\(palaces[c.g1]!.fw)、去＝\(palaces[c.g2]!.fw)、偏＝\(palaces[c.g3]!.fw)。", "05 · 十"))
        out.append(BlockItem("口诀", "生克口诀：木克土为干、土克水为旱、水克火为雾、火克金为霾、金克木为霜；金生水为雨、水生木为露、木生火为霞、火生土为夕、土生金为雹；" +
            "金金为雪、火火为电、木木为雷、水水为涝、土土为震。", "05 · 十"))
        out.append(BlockItem("案例015", "<b>天气推演</b>（赤口·大安·速喜）：预测全天天气。断法：「典型的雨转晴」；戌时雨→亥时大→子时小→丑时止→寅时晴→卯时大晴；高 36 度低 29 度；西北风。应验：未记反馈。技法标签：『典型的雨转晴』『逐时辰推移』『生克定温与风向』。", "07 · 十（015）"))
        return out
    }
    /* ---------- 风水：天向地座人入气 ---------- */
    private static func extraFengshui(_ c: JudgeContext) -> [BlockItem] {
        [
            BlockItem("核心断法", "风水三核心：坐向（天时气场影响）、形势（地理环境磁场影响）、入气（人与住宅感应），以楼盘坐向定外环境、以门向定内环境（026 第5页）。", "05 · 十一"),
            BlockItem("天向地座人入气", "天宫为向、地宫为座（偏）、人宫为入气大门（门向或来路）；天宫与地宫相同为正向。", "05 · 十一"),
            BlockItem("动土禁忌", "太岁神煞方位动土禁忌：流年太岁所在方位绝不可动土修造，犯太岁者易见灾祸（029 第1页）。", "05 · 十一"),
            BlockItem("案例026", "<b>农村家居风水吉凶</b>（速喜·空亡·小吉，巳时）：依报数测农村家居风水。断法：「天宫为速喜、为南，所以，基本向为南」；「地落空亡人在小吉，断房子盖在了水井或河流之上了」；财空、中子离家、夫妻争吵。应验：反馈「小河在原宅基下积了个水湾，垫起来盖的房子」。技法标签：『天向地座人入气』『空亡小吉断水井河流』。", "07 · 十一（026）"),
        ]
    }

    /* ---------- 测来意：单宫定大纲 ---------- */
    private static func extraIntent(_ c: JudgeContext) -> [BlockItem] {
        [
            BlockItem("核心断法", "刻分单宫定大纲，依单宫落宫阴阳定男女基调，大纲先定，后决细节（032）。", "05 · 十二"),
            BlockItem("分阴阳定六亲", "阳卦为男性之事或自身之事，阴卦为女性之事（母、妻、女）；再按求测者年龄定六亲（老阳为父、中阳为夫或兄弟、少阳为子，阴卦类推）。", "05 · 十二"),
            BlockItem("体用决事项", "体用时辰决事项类型：体克用为财帛利求，体用比和为同侪共谋，用克体为压力疾厄，用生体为贵人文书。", "05 · 十二"),
            BlockItem("案例032", "<b>刻分法测客来意</b>（刻分单宫起卦）：求测者进门不言所求之事测来意。断法：先分阴阳男女子事，再定六亲身份，后决疾厄/事业/婚恋事项。应验：坐堂待客口径，未记反馈。技法标签：『分阴阳定六亲决事项』『刻分起单宫』。", "07 · 十二（032）"),
        ]
    }

    /* ---------- 射覆：三宫物性分工 ---------- */
    private static func extraShefu(_ c: JudgeContext) -> [BlockItem] {
        [
            BlockItem("核心断法", "射覆用于缩小物品特征范围（五行、方圆、刚柔），不可妄断孤例；物品质量以三宫分工定成色（059、070）。", "05 · 十三"),
            BlockItem("三宫物性分工", "天宫为设计与图案样式，地宫为材质面料与生产工艺，人宫为成品最终质量与合规性；地克天主内在材质做工优于外观噱头。", "05 · 十三"),
            BlockItem("成色时效", "物品耐用性看五行生克，速喜火主外观快速磨损褪色，大安木水生主质地坚实耐用（059、093）。", "05 · 十三"),
            BlockItem("案例059", "<b>实物质量</b>（速喜·小吉·大安，申时）：问网店服装质量靠谱与否。断法：天＝设计/图案、地＝材质工艺、人＝成品质量；「中规中矩」「亲肤」，三吉过关，地克天内在做工优于外观。应验：未验。技法标签：『天设计地图案人成品』『地克天质胜于文』。", "07 · 十三（059）"),
        ]
    }

    /* ---------- 赌运：老师明确戒绝 ---------- */
    private static func extraGamble(_ c: JudgeContext) -> [BlockItem] {
        [
            BlockItem("戒断说明", "老师明确戒绝赌博占测：「不是什么事都能卜卦的，孩子」「无应卦」（044 第40行／019 行150）。断卦应心怀正念，本系统不提供输赢预测与断法，劝诫远离投机。", "05 · 十四"),
            BlockItem("案例019", "<b>打牌输赢</b>（速喜·留连·留连）：问打牌输赢。断法：天时生人＝牌运不错；留连＝焦灼各有胜负；师自认起卦错（22 时应为赤口），另断坐西。应验：求测人称「还是比较准」；师自认起卦错，另断坐西应验。技法标签：『师自认起卦错』『方位外应补充』。", "07 · 六（019）"),
        ]
    }

    /* ---------- 通用：落宫特性 / 方位 / 三宫相承 / 应期定位 ---------- */
    private static func extraGeneral(_ c: JudgeContext) -> [BlockItem] {
        [
            BlockItem("特性", "落宫 \(c.g3)：\(palaces[c.g3]!.xing)。核心动作词「<b>\(palaces[c.g3]!.act)</b>」。", "03 · 一"),
            BlockItem("方位", "落宫方位 \(palaces[c.g3]!.fw)；\(szTx(c.g3))；\(gxTx(c.g3))。", "03 · 一"),
            BlockItem("三宫相承", "三宫相承前因、经过、结果；生克纯属关系状态，生不改凶（天地二宫都生人宫而人宫是凶，仍然断凶，凶是目前现状）。", "05 · 〇"),
            BlockItem("应期定位", "远期先季节定大区间、次地支月、后取数定量，以年份地支五行钉死；近期三宫生克配时辰推移（03 · 25–27）。", "05 · 〇"),
            BlockItem("案例029", "<b>丢钱能否找回（示范）</b>（大安·赤口·空亡）：问丢钱能否找回。断法：「空亡落宫，就是找不到了」；前两宫大安起因未动、赤口口舌过程仅作参考，无需画蛇添足强行翻盘。应验：材料未写。技法标签：『空亡落宫就是找不到了』『前两宫不改落宫结果』。", "07 · 九（029）"),
        ]
    }
}
