import Foundation

/// The in-progress answer is local to this device and uses the existing per-record storage.
/// The saved reading and exported record change only when a response completes.
struct ReadingDraft: Equatable {
    var text = ""
    var ticket = ""
    var model = ""
    var note = ""

    private static func key(_ id: String) -> String { "xlr-reading.\(id)" }

    static func load(_ id: String) -> Self? {
        guard let row = RecStore.parseRows(KVStore.get(key(id))).first else { return nil }
        return Self(text: row["text"] ?? "", ticket: row["ticket"] ?? "",
                    model: row["model"] ?? "", note: row["note"] ?? "")
    }

    func save(_ id: String) {
        KVStore.put(Self.key(id), RecStore.dumpRows([[
            "text": text, "ticket": ticket, "model": model, "note": note
        ]]))
    }

    static func remove(_ id: String) { KVStore.remove(key(id)) }
}
