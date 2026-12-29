import Foundation
import SwiftUI
import WidgetKit

#if canImport(AppIntents)
import AppIntents

/// 小组件皮肤选择（跟随卦台或独立指定八套皮肤）。
@available(iOS 17.0, *)
enum WidgetSkinChoice: String, AppEnum {
    case followApp
    case hei
    case mg
    case glass
    case xuan
    case qing
    case dh
    case dou
    case bw

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "主题皮肤")
    }

    static var caseDisplayRepresentations: [WidgetSkinChoice: DisplayRepresentation] {
        [
            .followApp: DisplayRepresentation(title: "跟随卦台"),
            .hei: DisplayRepresentation(title: "黑夜 · 星穹"),
            .mg: DisplayRepresentation(title: "莫高窟 · 提灯"),
            .glass: DisplayRepresentation(title: "梦幻 · 琉璃"),
            .xuan: DisplayRepresentation(title: "宣纸 · 朱砂"),
            .qing: DisplayRepresentation(title: "青瓷 · 影青"),
            .dh: DisplayRepresentation(title: "敦煌 · 丹青"),
            .dou: DisplayRepresentation(title: "豆沙 · 暮陶"),
            .bw: DisplayRepresentation(title: "黑白 · 素璃")
        ]
    }

    func resolveSkinKey() -> String {
        switch self {
        case .followApp:
            return WidgetSharedStore.loadSkin()
        default:
            return rawValue
        }
    }
}

/// 极简小组件配置（长按「编辑小组件」）：支持指定皮肤、仅静候天时、隐私隐藏问事。
@available(iOS 17.0, *)
struct SuiwenWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "遂问"
    static var description = IntentDescription("未占时静候天时，占后静呈最近一卦；支持桌面一键起卦与换肤。")

    @Parameter(title: "主题皮肤", default: .followApp)
    var skinChoice: WidgetSkinChoice

    @Parameter(title: "仅静候天时（不显卦象）", default: false)
    var quietOnly: Bool

    @Parameter(title: "隐藏问事内容", default: false)
    var hideQuestion: Bool
}

/// 桌面一键轮换皮肤（原地切换，并标记待主 App 回前台时双向同步）。
@available(iOS 17.0, *)
struct WidgetCycleSkinIntent: AppIntent {
    static var title: LocalizedStringResource = "切换遂问皮肤"
    static var description = IntentDescription("在桌面小组件一键轮换八套皮肤，并与主应用同步。")

    func perform() async throws -> some IntentResult {
        _ = WidgetSharedStore.cycleSkin()
        return .result()
    }
}

/// 锁屏圆形小组件表盘样式（长按锁屏小组件自由切换）。
@available(iOS 17.0, *)
enum LockDialStyle: String, AppEnum {
    case astrolabe
    case seal

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "锁屏表盘风格")
    }

    static var caseDisplayRepresentations: [LockDialStyle: DisplayRepresentation] {
        [
            .astrolabe: DisplayRepresentation(title: "浑天星盘（十二辰刻线 + 巡行主星）"),
            .seal: DisplayRepresentation(title: "极简印章（双环方寸大字）")
        ]
    }
}

/// 锁屏小组件个性化配置（支持表盘风格、仅静候天时、解锁直达问事）。
@available(iOS 17.0, *)
struct SuiwenLockConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "遂问 · 锁屏"
    static var description = IntentDescription("自定义锁屏星盘风格与点击直达行为。")

    @Parameter(title: "圆形表盘风格", default: .astrolabe)
    var dialStyle: LockDialStyle

    @Parameter(title: "仅静候天时（不显卦象）", default: false)
    var quietOnly: Bool

    @Parameter(title: "点击直接问事（弹键盘）", default: true)
    var tapToAsk: Bool
}

#endif
