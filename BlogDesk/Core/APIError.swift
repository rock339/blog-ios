import Foundation

enum APIError: LocalizedError, Equatable {
    case invalidConfiguration(String)
    case insecureConnection
    case unauthorized
    case server(status: Int, message: String, needsTOTP: Bool)
    case decoding
    case transport(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration(let message):
            return message
        case .insecureConnection:
            return "出于安全考虑，仅允许通过 HTTPS 连接博客后台（调试构建可使用本机 localhost）。"
        case .unauthorized:
            return "登录已过期，请重新登录。"
        case .server(_, let message, _):
            return message
        case .decoding:
            return "服务器返回的数据无法解析，请确认后端版本与后台路径。"
        case .transport(let message):
            return "网络请求失败：\(message)"
        case .cancelled:
            return "请求已取消"
        }
    }

    var needsTOTP: Bool {
        if case .server(_, _, let needs) = self { return needs }
        return false
    }

    var isNotFound: Bool {
        if case .server(let status, _, _) = self { return status == 404 }
        return false
    }

    var isUnauthorized: Bool {
        if case .unauthorized = self { return true }
        if case .server(let status, _, _) = self { return status == 401 }
        return false
    }
}
