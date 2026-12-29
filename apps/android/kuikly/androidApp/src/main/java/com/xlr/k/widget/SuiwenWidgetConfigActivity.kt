package com.xlr.k.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.CheckBox
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity

/**
 * 遂问小组件轻量配置页（零额外依赖，支持添加时配置与长按桌面小组件重新编辑）。
 */
class SuiwenWidgetConfigActivity : AppCompatActivity() {

    private var appWidgetId: Int = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(Activity.RESULT_CANCELED)

        appWidgetId = intent?.extras?.getInt(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        val current = WidgetPrefs.load(this, appWidgetId)
        val darkMode = (resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK) ==
            android.content.res.Configuration.UI_MODE_NIGHT_YES

        val bg = if (darkMode) Color.parseColor("#121620") else Color.parseColor("#F5F2EB")
        val cardBg = if (darkMode) Color.parseColor("#1C2230") else Color.parseColor("#FFFFFF")
        val ink = if (darkMode) Color.parseColor("#F4F0E6") else Color.parseColor("#1C1A17")
        val dim = if (darkMode) Color.parseColor("#9DA5B8") else Color.parseColor("#6A635A")
        val accent = if (darkMode) Color.parseColor("#E8C47A") else Color.parseColor("#246E68")
        val onAccent = if (darkMode) Color.parseColor("#141822") else Color.WHITE

        fun dp(v: Int): Int = TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics
        ).toInt()

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(bg)
            setPadding(dp(20), dp(40), dp(20), dp(24))
        }

        val title = TextView(this).apply {
            text = "遂问 · 小组件"
            typeface = Typeface.SERIF
            textSize = 22f
            setTextColor(ink)
        }
        val subtitle = TextView(this).apply {
            text = "未占时静候天时，占后静呈最近一卦。"
            textSize = 13f
            setTextColor(dim)
            setPadding(0, dp(4), 0, dp(18))
        }
        root.addView(title)
        root.addView(subtitle)

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = GradientDrawable().apply {
                setColor(cardBg)
                cornerRadius = dp(16).toFloat()
            }
            setPadding(dp(16), dp(14), dp(16), dp(14))
        }

        val quietCheck = CheckBox(this).apply {
            text = "仅静候天时（始终显示当下时辰，不展示最近一卦）"
            isChecked = current.quietOnly
            setTextColor(ink)
            textSize = 14f
        }
        card.addView(quietCheck)

        val skinLabel = TextView(this).apply {
            text = "小组件皮肤"
            textSize = 13f
            setTextColor(dim)
            setPadding(0, dp(16), 0, dp(6))
        }
        card.addView(skinLabel)

        val options = buildList {
            add(WidgetInstanceConfig.SKIN_FOLLOW to "跟随遂问 App")
            for (p in WidgetPalette.all) add(p.key to p.name)
        }
        val radioGroup = RadioGroup(this).apply {
            orientation = RadioGroup.VERTICAL
        }
        val idToKey = HashMap<Int, String>()
        var checkedId = -1
        for ((idx, pair) in options.withIndex()) {
            val (key, label) = pair
            val rbId = 1000 + idx
            idToKey[rbId] = key
            val rb = RadioButton(this).apply {
                id = rbId
                text = label
                setTextColor(ink)
                textSize = 14.5f
                setPadding(dp(6), dp(6), dp(6), dp(6))
            }
            radioGroup.addView(rb)
            if (key == current.skinChoice) checkedId = rbId
        }
        if (checkedId != -1) radioGroup.check(checkedId) else radioGroup.check(1000)
        card.addView(radioGroup)

        val scroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f
            )
            addView(card)
        }
        root.addView(scroll)

        val saveBtn = Button(this).apply {
            text = "完成"
            textSize = 15f
            setTextColor(onAccent)
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                setColor(accent)
                cornerRadius = dp(12).toFloat()
            }
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, dp(46)
            ).apply { topMargin = dp(16) }
            setOnClickListener {
                val chosenSkin = idToKey[radioGroup.checkedRadioButtonId]
                    ?: WidgetInstanceConfig.SKIN_FOLLOW
                WidgetPrefs.save(
                    this@SuiwenWidgetConfigActivity,
                    appWidgetId,
                    WidgetInstanceConfig(
                        skinChoice = chosenSkin,
                        quietOnly = quietCheck.isChecked,
                    ),
                )
                val mgr = AppWidgetManager.getInstance(this@SuiwenWidgetConfigActivity)
                SuiwenWidgetUpdater.updateOne(this@SuiwenWidgetConfigActivity, mgr, appWidgetId)
                SuiwenWidgetUpdater.scheduleNextShichenTick(this@SuiwenWidgetConfigActivity)

                val result = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                setResult(Activity.RESULT_OK, result)
                finish()
            }
        }
        root.addView(saveBtn)

        setContentView(root)
    }
}
