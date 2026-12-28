import Foundation

extension JudgeEngine {
    private static let G = JudgeData.G
    private static let GYY = JudgeData.GYY
    private static let COMMON = JudgeData.COMMON
    private static let COMMON_XINFA = JudgeData.COMMON_XINFA
    private static let YQ = JudgeData.YQ

    private static func gWx(_ g: String) -> String { G[g]?.wx ?? "" }

    private static let SHIER = [
        "大安": "事业（动）＋命（静）",
        "留连": "田宅（动）＋奴仆（静）",
        "速喜": "感情（动）＋夫妻（静）",
        "赤口": "疾厄（动）＋兄弟（静）",
        "小吉": "驿马（动）＋子女（静）",
        "空亡": "福德（动）＋父母（静）",
    ]

    static func buildBlocks(_ c: JudgeContext) -> [JudgeBlock] {
        var B: [JudgeBlock] = []
        let g1 = c.g1
        let g2 = c.g2
        let g3 = c.g3
        let gg = G[g3]!

        /* ---- 0 理法根基 ---- */
        var lf: [BlockItem] = []
        lf.append(
            BlockItem(
                "框架",
                "理法是根基，类象是辅助。<b>六神优先于五行</b>——原文：「六神才是道家小六壬最核心的符号 也是道家小六壬这套占卜术的根本」" +
                    "「为什么说断卦要优先以六神为主 不要一上来就五行生克」；宫义由所问决定——「问什么，是什么」；" +
                    "类象不够用时才合八卦五行——「五行本身也有类象 只不过，我们在小六壬当中，优先考虑的是六神类象」。",
                "01 · 6.3 / 8"
            )
        )
        lf.append(
            BlockItem(
                "阴阳",
                "六宫阴阳<b>以吉凶定</b>（大安 · 速喜 · 小吉为阳，留连 · 赤口 · 空亡为阴）。同一宫在不同层次上阴阳可以不同" +
                    "——速喜从吉凶看为阳，从八卦看是离＝中女＝<b>阴卦</b>；赤口「我们平常断的时候，赤口还是多以阴的信息用的」。" +
                    "原文：「卦分阴阳要按卦主、卦事、卦性等去分析」——<b>引用时要说清是哪一层的阴阳。</b>",
                "01 · 5.2"
            )
        )
        lf.append(
            BlockItem(
                "本卦三宫",
                [("天", g1), ("地", g2), ("人", g3)].map { title, gua in
                    "<b>\(gua)</b>（\(gWx(gua)) · \(GYY[gua] ?? "") · \(G[gua]?.gan ?? "")）\(title)宫"
                }.joined(separator: "　／　") + "。",
                "01 · 7.4"
            )
        )
        lf.append(BlockItem("落宫天干", ganTx(g3) + "。两干之间的关系就是这一宫性情的来由——这是「<b>类象为什么长这样</b>」的答案。", "01 · 7.4"))
        lf.append(BlockItem("落宫名号", szTx(g3) + "；" + gxTx(g3) + "。", "01 · 7.3 / 8"))
        lf.append(
            BlockItem(
                "卦象怎么读",
                "这里的卦是<b>单宫的固定属性</b>（六宫配后天方位：大安＝震（东）、速喜＝离（南）、赤口＝兑（西）、小吉＝坎（北）、留连＝巽坤乾艮（四隅）、空亡＝中宫），" +
                    "<b>不是本卦的卦名</b>。原文：「八卦在小六壬体系中，一般不直接解读对应单个宫位的八卦含义 大部分时候，是利用象卦法，取出八卦」。" +
                    "取卦只有<b>象卦法</b>一条路——三宫按吉凶分阴阳（大安 · 速喜 · 小吉＝阳，留连 · 赤口 · 空亡＝阴）自上而下取三爻，" +
                    "例「赤口、赤口、大安，阴阴阳为震卦」。⛔ 六宫↔卦名的一一对应表材料里<b>没有</b>；原文只说「不许按卦名硬套卦义」，所以落宫的卦不能当本卦的卦名用。" +
                    "按象卦法现推：三小吉＝阳阳阳＝<b>乾</b>（这一句是照规则推的，不是原文举例），不是「坎为水」。",
                "01 · 3.2（065 / 057 第13页）/ 13"
            )
        )
        lf.append(
            BlockItem(
                "十二宫",
                "六宫各配<b>应事宫（动）＋本命宫（静）</b>：" + (SHIER[g3] ?? "") +
                    "。原文：「大安为青龙，为事业宫，主工作、学业，官职」「事业宫主外为动态宫，命宫在内为静态宫」；" +
                    "「小六壬是应事神断之术…但又不脱离本命之法」。⛔ 「大安＝事业宫」不等于大安只断事业——宫义仍由所问决定。",
                "01 · 8.4（063 第1–3页）"
            )
        )
        let gsAll = [g1, g2, g3]
        if (gsAll.contains("留连")) {
            lf.append(
                BlockItem(
                    "留连 · 腾蛇",
                    "<b>腾蛇＝留连的神煞之名</b>——原文：「留连就是隐藏在四个角专门捣乱的鬼」「所以，留连又为小人、为腾蛇」；" +
                        "留连为四方土、四季之土，因「拐弯转角」而「不通畅」，故主「缓慢」「停 滞」「拖延」「暗昧」「纠缠」「暂留」。留连的「缠」不只是「凶」，根在这里。",
                    "01 · 8.3（014 第7页 / 065 第2页）"
                )
            )
        }
        if (gsAll.contains("空亡")) {
            lf.append(
                BlockItem(
                    "空亡 · 勾陈",
                    "<b>勾陈为中央土</b>——原文：「为中央，为勾陈，为土」「空亡为神」；「其空亡之点为灵空太极点，不在四 季中，与时间无关，仅空间为中」。" +
                        "所以空亡既主极凶、也主无事——「空亡卦要么就没有病，要么就是很凶啊」。",
                    "01 · 8.3（014 第6页 / 065 第3页）"
                )
            )
            lf.append(BlockItem("空亡 · 位在中央", "空亡本职在中央：065「不在四季，位在中央」；八卦上配艮（东北）只是方位上的挂靠，不是本体。", "01 · 8.2"))
        }
        B.append(JudgeBlock("0", "理法根基", "本卦用得到的那几条", lf))

        /* ---- A 主断 ---- */
        let luoTx = c.cat.luo?[g3] ?? gg.xing
        var a: [BlockItem] = []
        a.append(BlockItem("落宫", "<b>\(g3)</b>　\(gg.jx)　\(gg.wx)　核心动作词「<b>\(gg.act)</b>」"))
        a.append(
            BlockItem(
                "取用",
                "<b>\(g3)</b> 的类象（素材库，非全集）：\(gg.lei)。<br>★ <b>宫义由所问之事决定</b>（问什么，是什么）——上面这些不是「本宫只断这些」；" +
                    "原文：「落宫不可能包含所有的信息，否则就乱了」「其它的都要在卦里面或转太极点去看」。类象不够用时，用<b>八卦＋五行</b>推" +
                    "（「五行本身也有类象 只不过，我们在小六壬当中，优先考虑的是六神类象」）。",
                "01 · 8 / 04 · Ⓐ"
            )
        )
        a.append(
            c.cat.luo != nil ? BlockItem("在" + c.cat.name, luoTx, "05 占法应用")
            : BlockItem("归类", "此问未归入专类，只用落宫／体用／三宫。类象不够用时，按引申法用<b>八卦＋五行</b>推。", "05 占法应用")
        )
        a.append(BlockItem("宫性", "\(gg.xing)。方位 \(gg.fw)、\(szTx(g3))、\(gxTx(g3))。", "03"))
        a.append(
            BlockItem(
                "程度",
                "凶与不凶看落宫就行，<b>凶的程度才结合月令</b>。要辨的另一头是「这个吉凶对谁、有多重」——原文：「吉凶难辨三处：成败对当事人是否真坏、与当事人利害多大、卦师是否把此事当回事」（049 第2页，B 级整理）。",
                "04 · Ⓒ（029 第11页）/ Ⓗ（049 第2页）"
            )
        )
        if (g3 == "大安") {
            a.append(
                BlockItem(
                    "大安也可以是凶",
                    "「大安卦表示事已定局，已无可改变」——定局可以定的是<b>坏局</b>；「大安的大吉在以上的卦例中其实并不冲突」。",
                    "04 · Ⓗ（049 第2页）"
                )
            )
        }
        B.append(JudgeBlock("A", "主断 · 落宫", "先看落宫——它决定九成", a))

        /* ---- B 体用 ---- */
        let need = "事非最终结果、还有后续 / 吉凶不明确 / 卦或事复杂特殊"
        B.append(
            JudgeBlock(
                "B", "体用", "体＝落宫，用＝起卦时辰",
                [
                    BlockItem("关系", "<b>\(c.bu.t)　\(c.bu.jx)</b>　\(c.bu.txt)", "04 · Ⓓ"),
                    BlockItem("怎么来的", c.bu.why + "。", "04"),
                    BlockItem("要不要看", "体用只在三种情况之一才看：\(need)。<b>不需要就不要展开</b>——体用只看将来走势，不看当下结果。", "04 · Ⓓ"),
                ]
            )
        )

        /* ---- C 三宫 ---- */
        let role = [
            "起因 · 时间 · 长辈上级政策 · 财源",
            "经过 · 空间 · 环境财库 · 兄弟同事",
            "结果 · 当下 · 当事人本身",
        ]
        var ci: [BlockItem] = []
        for (i, g) in [g1, g2, g3].enumerated() {
            let label = ["天宫", "地宫", "人宫"][i]
            ci.append(
                BlockItem(
                    label,
                    "<b>\(g)</b>（\(gWx(g)) · \((G[g]?.jx ?? ""))）＝" + role[i] +
                        (i == 2 ? "" : "；对落宫：" + relTo(g, g3))
                )
            )
        }
        ci.append(BlockItem("读法", COMMON["san"] ?? "", "04 · Ⓒ"))
        ci.append(BlockItem("冲突", "三宫打架时听<b>中心点</b>，转到与所问那件事相关的那一宫（017 的例子里他是这么点的）：「虽然结果是留连，但问题关健在哪，在速喜宫呢」「速喜宫为中心点」；同例他点明的理由是「整个事件以地利为中心，而他问的又是感情」。", "04 · Ⓒ（017 第13页）"))
        ci.append(BlockItem("注意", (COMMON["wuji"] ?? "") + " " + (COMMON["shengke"] ?? ""), "04 · Ⓒ"))
        B.append(JudgeBlock("C", "三宫", "天宫 / 地宫 / 人宫", ci))

        /* ---- T 太极点与转太极（SYS 第 6 节有，证据页原先没有这块） ---- */
        var tb: [BlockItem] = []
        tb.append(BlockItem("是什么", "太极点＝这件事的核心；<b>默认就是人宫，也就是落宫</b>。原文：「太极点就是事件的核心」「转要有转的理由」「不会无缘无故的转的」。", "04 · Ⓔ（031 第1页）"))
        tb.append(BlockItem("三种转法", "① <b>六亲转</b>（关系：「问何时结婚，女问，克我者为夫，以此论」；男问则取我克者＝妻财，同属六亲转）② <b>事件转</b>（按当时状态定谁是谁）③ <b>神煞转</b>（看落宫神煞被何克，转到克它的那一宫，如青龙→白虎＝赤口）。原文：「但六亲和事件用的多，神煞很少会用的」。", "04 · Ⓔ（031 / 033 / 011）"))
        tb.append(BlockItem("禁转", "没有交叉／没有理由的不转；事件性质对不上神煞的不转（问工作非争执「那就不用转了」）；能不转就不转（「可以不用转太极点啊」）；不需要就不转（「转太极等等，不需要就没必要」）；卦主没问的不许添（「画蛇添足」）；不许顺推下一宫冒充转太极；不许另起卦代转；不许用属相转太极；主题定了不许被吉凶牵走（「你不要老是偏离太极点（主题）好不好？」）。", "04 · Ⓔ（E7，031 第2页 / 011 / 008 / 022）"))
        tb.append(BlockItem("转出的宫", "<b>不再以落宫吉凶论，只作取象</b>——「因太极转换后，落宫吉凶已无意义了」；但它与前两宫、与体用的关系仍成立。转后时辰跟着走：「转完正好过申到酉，取新时为体用」。", "04 · Ⓔ（E6 / E8）"))
        B.append(JudgeBlock("T", "太极点 · 转太极", "要转必须有理由", tb))

        /* ---- D 专门判据（按事类给一组「此类事的专门取象」） ---- */
        let ext = extrasOf(c.catKey, c)
        if !ext.isEmpty { B.append(JudgeBlock("D", "专门判据 · " + c.cat.name, "此类事的专门取象", ext)) }

        /* ---- E 应期 ---- */
        B.append(
            JudgeBlock(
                "E", "应期", "什么时候应验",
                [
                    BlockItem("区间", "六神四季属位：<b>\(g3) → \(gg.ji)</b>。", "03 · 六"),
                    BlockItem("三步", YQ["step"] ?? "", "03 · 六"),
                    BlockItem("警告", YQ["warn"] ?? "", "03 · 六"),
                    BlockItem("硬约束", YQ["hard"] ?? "", "03 · 六"),
                    BlockItem("近口径", YQ["modern"] ?? "", "03 · 六"),
                    BlockItem("要数字", "问的是「几个／几名／多少／几号／多远」，另见下面「<b>数</b>」那一条——<b>数不等于应期</b>。", "03"),
                ]
            )
        )

        /* ---- F 数 · 取数与数应 ---- */
        B.append(
            JudgeBlock(
                "F", "数 · 取数与数应", "要不要给数字、给哪个数",
                [
                    BlockItem(
                        "能断什么",
                        "数不只断应期：应期、数量的权衡、事物多少、名次、分数、金额、日期、距离——<b>问什么，就以什么取数</b>。" +
                            "原话：「就算别人问的是数字性问题，你也要先以 卦的吉凶论事，然后才看数字。」",
                        "03 · 五（068 第3页）"
                    ),
                    BlockItem(
                        "取数池",
                        "落宫 <b>\(g3)</b> 的固定三数：<b>\(gg.san)</b>。排位轮回叠上后为 <b>\(gg.ying)</b>（第 1 组＝排位轮回，后两组＝另两数）。正常情况下<b>只用这套</b>。",
                        "03 · 五（068）"
                    ),
                    BlockItem(
                        "次第",
                        "① 先吉凶、后数字——数字性问题也一样<br>② 排位数多用于名次与两位数以上的首位数，取年份则落最后<br>③ 先定尾数，再定前面的数<br>" +
                            "④ 尾数按该宫用时的阴阳定奇偶<br>⑤ 首位大小看生克与卦之吉凶：天克人／人克地取小数、受生取大数，失利之卦取小数<br>" +
                            "⑥ 据卦问者男女、题之性质、三宫生克之迟缓，附以上下浮动<br>⑦ 体用为参考（体＝落宫，用＝时辰）　⑧ 阴阳之合则两数都用<br>" +
                            "⑨ 明数不合适才取隐藏数　⑩ 历法默认农历，问阳历则取阳历　⑪ 0 取 10",
                        "03 · 五"
                    ),
                    BlockItem("别用错", "本命数／五行数（\(g3) → \(gg.ben)）属<b>空间数</b>（038：定数是空间、变数是时间），日常取数「一般取本宫位数」，不要拿它当主力。", "03 · 五 / 01 · 9.2"),
                    BlockItem("不许", "天干数、地支数、神煞数：原文说「可以有」，但「卜法卷用的不多」，本材料未展开——问到就说没有，不许自行补算。", "03 · 五"),
                ]
            )
        )

        /* ---- H 出口前的自查 ---- */
        if !COMMON_XINFA.isEmpty {
            B.append(
                JudgeBlock(
                    "H", "出口前的自查", "心法纪律",
                    COMMON_XINFA.enumerated().map { i, text in BlockItem(String(i + 1), text) }
                )
            )
        }

        /* ---- I 边界 ---- */
        B.append(
            JudgeBlock(
                "I", "边界与存疑", "请读完再用",
                [
                    BlockItem("来源", "规则出自 docs\\体系 00–07（卦例逐字提炼，引文逐字核过）；凡材料未讲者本页不补，不作依据的材料不立条。", "00"),
                    BlockItem("缺口", "六亲全表、命法卷、修法卷、穿法卷材料中<b>没有</b>，本页不代补。", "00"),
                    BlockItem("存疑", "材料间冲突（天地宫有无吉凶、转出宫论不论吉凶、婚否看天地还是天人、小吉纯阳与阴水……）已在 <b>04 / 05 的冲突条</b>与 <b>01 · 14</b> 如实并列，本页以「老师明文＋用户裁定」为准，不硬统一。", "01 · 14 / 04 / 05"),
                    BlockItem("层级", "术数是一套认识问题的思路，<b>不替代医疗、法律、财务等专业意见</b>。结论只到「参考」层级。", "整理者"),
                ]
            )
        )

        return B
    }
}

extension JudgeEngine {
    static func gBlock(_ c: JudgeContext) -> JudgeBlock {
        let guaElements = ["兑": "金", "巽": "木", "离": "火", "坤": "土", "艮": "土",
                           "乾": "金", "坎": "水", "震": "木"]
        let reverseControl = Dictionary(uniqueKeysWithValues: JudgeData.KE.map { ($1, $0) })
        let reverseGenerate = Dictionary(uniqueKeysWithValues: JudgeData.SHENG.map { ($1, $0) })
        let sequence = [c.g1, c.g2, c.g3]
        let pans = [("天盘", [2, 0, 1], "人、天、地"),
                    ("地盘", [0, 1, 2], "天、地、人"),
                    ("人盘", [0, 2, 1], "天、人、地")]
        func palace(for wx: String) -> String {
            if wx == "土" { return "留连／空亡" }
            return JudgeData.gong.first { gWx($0) == wx } ?? wx
        }
        var items = [
            BlockItem("排法",
                      "原文：<b>「天盘的排列：人、天、地；地盘的排列：天、地、人；人盘的排列：天、人、地」</b>。三爻<b>自上而下</b>排，" +
                      "按六宫阴阳（大安 · 速喜 · 小吉＝阳，留连 · 赤口 · 空亡＝阴）。<b>地盘＝原卦序</b>（原文问答：「地盘就是原卦？」「是的」）。" +
                      "各盘即<b>把本层原宫排在正中</b>——原文：「把天盘的速喜放中间，为天人合一」。", "04 · Ⓕ（092）")
        ]
        for (index, pan) in pans.enumerated() {
            let (name, order, label) = pan
            let p = order.map { sequence[$0] }
            let x = xiangOf(p[0], p[1], p[2])
            let ref = sequence[index]
            let a = gWx(ref)
            let b = guaElements[x.gua] ?? ""
            let relation: String
            let detail: String
            func transformed(_ map: [String: String], direction: String) -> String {
                let changed = sequence.map { palace(for: map[gWx($0)] ?? "") }.joined(separator: " · ")
                return "三宫全转：每宫换「\(direction)」的宫 ⇒ <b>\(changed)</b>。"
            }
            if a == b {
                relation = "比和"
                detail = "比和——本盘<b>不变</b>（原文：「那就不变」）。"
            } else if JudgeData.KE[a] == b {
                relation = "宫克卦（「克外」）"
                detail = transformed(JudgeData.KE, direction: "被它克")
            } else if reverseControl[a] == b {
                relation = "卦克宫"
                detail = transformed(reverseControl, direction: "克它")
            } else if reverseGenerate[a] == b {
                relation = "卦生宫（「生出／生进」）"
                detail = transformed(reverseGenerate, direction: "生它")
            } else if JudgeData.SHENG[a] == b {
                relation = "宫生卦"
                detail = "此向原文无实例，不转（仅标出）。"
            } else {
                relation = ""
                detail = ""
            }
            let names = p.map { "\($0)（\(JudgeData.GYY[$0] ?? "")）" }.joined(separator: " · ")
            let original = name == "地盘" ? "　（原序，即本卦）" : ""
            items.append(BlockItem("\(name)（\(label)）",
                                   "\(names)　＝ \(x.yy)　⇒ <b>\(x.gua)卦</b>\(original)<br>\(x.gua)：\(x.xiang)。" +
                                   "<br>本层原宫 × 卦：\(ref)（\(a)）× \(x.gua)（\(b)）＝ <b>\(relation)</b>。\(detail)", "04 · Ⓕ（092）"))
        }
        items.append(BlockItem("变宫法则",
                               "每盘以「<b>本层原宫 × 该盘卦</b>」五行定关系，把三宫<b>同方向全转一遍</b>（输出仍按天·地·人）：<b>宫克卦</b>→每宫换「被它克」的；" +
                               "<b>卦克宫</b>→每宫换「克它」的；<b>卦生宫</b>（原文「生出／生进」）→每宫换「生它」的；<b>比和</b>→不变。" +
                               "五行归宫：木大安 · 火速喜 · 金赤口 · 水小吉 · <b>土＝留连（阴）／空亡（阳），取土时按阴阳择一</b>。", "04 · Ⓕ（092/022）"))
        items.append(BlockItem("用途",
                               "具象只作<b>读象</b>：老师原话「我很少用三宫具象法」「只有在复杂的事需要细剖时才用」「越拆细，越容易出错」。三盘分读<b>前因 → 中段 → 后果</b>。",
                               "04 · Ⓕ（092 / 022）"))
        return JudgeBlock("G", "三宫具象（三盘＋变宫）", "只读象，不读吉凶", items)
    }
}
