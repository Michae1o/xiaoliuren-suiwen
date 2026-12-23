package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import kotlinx.coroutines.delay
import platform.Foundation.NSNotificationCenter

/* 全局小提示（iOS 侧桥接到原生 SwiftUI 液态玻璃胶囊 `NativeToast.swift`）：
   不再拦截底层点击，提示显示期间用户可继续正常操作。 */
@Composable
internal fun AppToast() {
    val msg = Session.toast
    if (msg.isEmpty()) return

    LaunchedEffect(msg) {
        NSNotificationCenter.defaultCenter.postNotificationName(
            "xlrToast",
            null,
            mapOf("msg" to msg),
        )
        delay(2050)
        if (Session.toast == msg) Session.toast = ""
    }
}
