package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import com.tencent.kuikly.compose.foundation.layout.BoxWithConstraints
import com.tencent.kuikly.compose.foundation.layout.Column
import com.tencent.kuikly.compose.foundation.layout.Row
import com.tencent.kuikly.compose.foundation.layout.Spacer
import com.tencent.kuikly.compose.foundation.layout.height
import com.tencent.kuikly.compose.foundation.layout.padding
import com.tencent.kuikly.compose.ui.Alignment
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.platform.LocalDensity
import com.tencent.kuikly.compose.ui.unit.dp

@Composable
internal fun DocView(raw: String, bigFirst: Boolean = true, modifier: Modifier = Modifier) {
    if (raw.isBlank()) {
        Text_(
            text = "还没有断辞。点下面的「让模型解卦」让它解。",
            fontSize = 12.5f,
            lineHeight = 22f,
            color = KY_DIM2,
            modifier = modifier,
        )
        return
    }
    BoxWithConstraints(modifier) {
        val width = maxWidth.value
        val blocks = remember(raw, bigFirst) { docBlocks(raw, bigFirst) }
        Column { blocks.forEach { b -> DocBlockView(b, width) } }
    }
}

/** 单块渲染（叁页把它拆成 LazyColumn 的多个 item —— Kuikly 里一整块超高 item 不好滚） */
@Composable
internal fun DocBlockView(b: DocBlk, width: Float) {
    when (b) {
        is DocBlk.Gap -> Spacer(modifier = Modifier.height(7.dp))
        is DocBlk.H -> Text_(
            text = stripBold(b.t),
            fontSize = 13f,
            lineHeight = 21f,
            weight = 500,
            color = KY_INK,
            modifier = Modifier.padding(top = 14.dp, bottom = 4.dp),
        )
        is DocBlk.P -> when (b.kind) {
            /* 本机速断：整句就是结论 ⇒ 大字（判词判定色、括注灰小）*/
            1 -> {
                val v = remember(b.t) { docVerdict.find(b.t) }
                if (v != null) {
                    Row(verticalAlignment = Alignment.Bottom) {
                        Text_(
                            text = stripBold(v.groupValues[2]),
                            fontSize = 30f,
                            lineHeight = 42f,
                            weight = 500,
                            serif = true,
                            letterSpacing = 1.0f,
                            color = KY_JYC,
                        )
                        Text_(
                            text = "（" + v.groupValues[3] + "）",
                            fontSize = 17f,
                            lineHeight = 28f,
                            color = KY_DIM2,
                            modifier = Modifier.padding(start = 2.dp, bottom = 6.dp),
                        )
                    }
                    val tail = v.groupValues[5]
                    if (tail.isNotBlank()) RichText_(text = tail, fontSize = 13.5f, lineHeight = 26f, color = KY_DIM)
                } else {
                    val title = stripBold(b.t)
                    Text_(
                        text = title,
                        fontSize = readingTitleSize(title, width / LocalDensity.current.fontScale, 30f),
                        lineHeight = 42f,
                        weight = 500,
                        serif = true,
                        letterSpacing = 1.0f,
                        color = KY_JYC,
                    )
                }
            }
            /* 模型结论块：字号/字体与本机速断一致（衬线 + 判定色），
               「判定词（括注）」那种短句直接立 30；整句结论（模型常写成一句话）用 20，
               免得三十个字全撑成标题。 */
            2 -> {
                val v = remember(b.t) { docVerdict.find(b.t) }
                if (v != null) {
                    Row(verticalAlignment = Alignment.Bottom) {
                        Text_(
                            text = stripBold(v.groupValues[2]),
                            fontSize = 30f,
                            lineHeight = 42f,
                            weight = 500,
                            serif = true,
                            letterSpacing = 1.0f,
                            color = KY_JYC,
                        )
                        Text_(
                            text = "（" + v.groupValues[3] + "）",
                            fontSize = 17f,
                            lineHeight = 28f,
                            color = KY_DIM2,
                            modifier = Modifier.padding(start = 2.dp, bottom = 6.dp),
                        )
                    }
                    val tail = v.groupValues[5]
                    if (tail.isNotBlank()) RichText_(text = tail, fontSize = 13.5f, lineHeight = 26f, color = KY_DIM)
                } else {
                    val s = stripBold(b.t)
                    val big = s.length <= 16
                    Text_(
                        text = s,
                        fontSize = readingTitleSize(s, width / LocalDensity.current.fontScale, if (big) 30f else 20f),
                        lineHeight = if (big) 37f else 31f,
                        weight = 500,
                        serif = true,
                        letterSpacing = 1.0f,
                        color = KY_JYC,
                    )
                }
            }
            3 -> Text_(
                text = b.t, fontSize = 13.5f, lineHeight = 21f, color = KY_DIM2,
                modifier = Modifier.padding(vertical = 3.dp),
            )
            else -> RichText_(text = b.t, fontSize = 13.5f, lineHeight = 26f, color = KY_DIM)
        }
    }
}
