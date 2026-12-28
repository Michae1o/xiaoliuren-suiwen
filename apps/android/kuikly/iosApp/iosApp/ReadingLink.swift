import Foundation

enum ReadingLink {
    private static var scheme: String? {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
        return (types?.first?["CFBundleURLSchemes"] as? [String])?.first
    }

    static func url(id: String) -> URL? {
        guard let scheme, valid(id) else { return nil }
        return URL(string: "\(scheme)://reading/\(id)")
    }

    static func recordID(_ url: URL) -> String? {
        let id = url.lastPathComponent
        guard let expected = self.url(id: id), url == expected else { return nil }
        return id
    }

    private static func valid(_ id: String) -> Bool {
        id.first == "c" && (2...24).contains(id.count) &&
            id.dropFirst().utf8.allSatisfy { (48...57).contains($0) }
    }
}
