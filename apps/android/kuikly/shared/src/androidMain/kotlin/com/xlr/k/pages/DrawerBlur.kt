package com.xlr.k.pages

import androidx.compose.runtime.Composable
import com.tencent.kuikly.compose.extension.MakeKuiklyComposeNode
import com.tencent.kuikly.compose.foundation.layout.fillMaxSize
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.core.base.Attr
import com.tencent.kuikly.core.base.DeclarativeBaseView
import com.tencent.kuikly.core.base.event.Event

internal class DrawerBlurAttr : Attr() {
    fun configure(token: Int) {
        "blurToken" with token
        touchEnable(false)
    }
}

internal class DrawerBlurNode : DeclarativeBaseView<DrawerBlurAttr, Event>() {
    override fun createAttr() = DrawerBlurAttr()
    override fun createEvent() = Event()
    override fun viewName() = "XLRDrawerBlur"
}

@Composable
internal fun DrawerBlurBackdrop(token: Int) {
    MakeKuiklyComposeNode(
        factory = { DrawerBlurNode() },
        modifier = Modifier.fillMaxSize(),
        viewUpdate = { node -> node.attr { configure(token) } },
    )
}
