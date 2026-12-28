import Foundation

/// 兼容旧版 Kuikly/PlatformIos 的本地 KV 存储（沿用 `xlr-k-llm.` 前缀，覆盖升级 100% 保留老数据）。
enum KVStore {
    private static let prefix = "xlr-k-llm."

    static func get(_ key: String) -> String? {
        UserDefaults.standard.string(forKey: prefix + key)
    }

    static func put(_ key: String, _ value: String) {
        UserDefaults.standard.set(value, forKey: prefix + key)
    }

    static func remove(_ key: String) {
        UserDefaults.standard.removeObject(forKey: prefix + key)
    }
}

/// 应用环境信息（变体、版本号、引导状态）。
enum AppEnv {
    static var versionString: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return build.isEmpty ? short : "\(short) (\(build))"
    }

    static var sysPrompt: String {
        PromptData.sys
    }
}
