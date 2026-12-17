import Foundation

enum BlogFormat {
    private static let serverFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private static let displayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func parse(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if let d = serverFormatter.date(from: trimmed) { return d }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: trimmed) { return d }
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: trimmed)
    }

    static func dateTime(_ raw: String) -> String {
        guard let d = parse(raw) else { return raw.isEmpty ? "—" : raw }
        return displayFormatter.string(from: d)
    }

    static func day(_ raw: String) -> String {
        guard let d = parse(raw) else { return "—" }
        return dayFormatter.string(from: d)
    }

    static func relative(_ raw: String) -> String {
        guard let d = parse(raw) else { return raw.isEmpty ? "—" : raw }
        let seconds = Date().timeIntervalSince(d)
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(Int(seconds / 60)) 分钟前" }
        if seconds < 86400 { return "\(Int(seconds / 3600)) 小时前" }
        if seconds < 86400 * 30 { return "\(Int(seconds / 86400)) 天前" }
        return day(raw)
    }
}

enum Base64URL {
    static func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func decode(_ string: String) -> Data? {
        var s = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = s.count % 4
        if remainder > 0 {
            s += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: s)
    }
}

enum StatusMeta {
    static func postLabel(_ status: String) -> String {
        switch status {
        case "published": return "已发布"
        case "draft": return "草稿"
        case "hidden": return "隐藏"
        default: return status
        }
    }

    static func postIcon(_ status: String) -> String {
        switch status {
        case "published": return "checkmark.seal.fill"
        case "draft": return "square.and.pencil"
        case "hidden": return "eye.slash.fill"
        default: return "circle"
        }
    }

    static func commentTint(_ status: String) -> String {
        switch status {
        case "approved": return "moss"
        case "pending": return "amber"
        case "rejected": return "cinnabar"
        default: return "inkSecondary"
        }
    }
}

func parseTags(_ text: String) -> [String] {
    let separators = CharacterSet(charactersIn: ",，#\n\t")
    var seen = Set<String>()
    var out: [String] = []
    for piece in text.components(separatedBy: separators) {
        let tag = piece.trimmingCharacters(in: .whitespacesAndNewlines)
        if tag.isEmpty || seen.contains(tag) { continue }
        seen.insert(tag)
        out.append(tag)
    }
    return out
}

func normalizeAdminPath(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    if trimmed.isEmpty { return "admin" }
    return trimmed
}
