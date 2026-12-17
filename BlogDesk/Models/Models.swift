import Foundation

// MARK: - 会话

struct SessionInfo: Decodable {
    let authenticated: Bool
    let username: String?
    let csrf: String?
    let site: String?
    let version: String?
    let totpEnabled: Bool?
    let recoveryLeft: Int?

    enum CodingKeys: String, CodingKey {
        case authenticated, username, csrf, site, version
        case totpEnabled = "totp_enabled"
        case recoveryLeft = "recovery_left"
    }
}

struct LoginResponse: Decodable {
    let csrf: String
    let username: String
    let recoveryUsed: Bool?
    let recoveryLeft: Int?

    enum CodingKeys: String, CodingKey {
        case csrf, username
        case recoveryUsed = "recovery_used"
        case recoveryLeft = "recovery_left"
    }
}

struct LoginRequest: Encodable {
    let username: String
    let password: String
    let code: String
    let captchaNonce: String
    let captchaAnswer: String

    enum CodingKeys: String, CodingKey {
        case username, password, code
        case captchaNonce = "captcha_nonce"
        case captchaAnswer = "captcha_answer"
    }
}

struct CaptchaResponse: Decodable {
    let nonce: String
    let image: String
}

struct AckResponse: Decodable {
    let ok: Bool?
    let message: String?
}

// MARK: - 文章

struct BlogCategory: Decodable, Identifiable, Hashable {
    let id: Int64
    let name: String
    let slug: String
    let description: String?
    let sortOrder: Int?
    let count: Int?

    enum CodingKeys: String, CodingKey {
        case id, name, slug, description, count
        case sortOrder = "sort_order"
    }
}

struct CategoryListResponse: Decodable {
    let items: [BlogCategory]
}

struct BlogPost: Decodable, Identifiable, Hashable {
    let id: Int64
    let title: String
    let slug: String
    let content: String
    let excerpt: String
    let tags: [String]
    let cover: String
    let readTime: Int
    let views: Int
    let status: String
    let featured: Bool
    let allowComment: Bool
    let categoryID: Int64
    let categoryName: String?
    let categorySlug: String?
    let createdAt: String
    let updatedAt: String
    let commentCount: Int

    enum CodingKeys: String, CodingKey {
        case id, title, slug, content, excerpt, tags, cover, views, status, featured
        case readTime = "read_time"
        case allowComment = "allow_comment"
        case categoryID = "category_id"
        case categoryName = "category_name"
        case categorySlug = "category_slug"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case commentCount = "comment_count"
    }
}

struct PostListResponse: Decodable {
    let items: [BlogPost]
    let total: Int
    let page: Int?
    let perPage: Int?

    enum CodingKeys: String, CodingKey {
        case items, total, page
        case perPage = "per_page"
    }
}

struct PostSaveRequest: Encodable {
    let title: String
    let slug: String
    let content: String
    let excerpt: String
    let cover: String
    let tags: [String]
    let status: String
    let featured: Bool
    let allowComment: Bool
    let categoryID: Int64
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case title, slug, content, excerpt, cover, tags, status, featured
        case allowComment = "allow_comment"
        case categoryID = "category_id"
        case createdAt = "created_at"
    }
}

struct PostSaveResponse: Decodable {
    let id: Int64
    let slug: String
}

struct PreviewRequest: Encodable {
    let content: String
}

struct PreviewResponse: Decodable {
    let html: String
}

// MARK: - 评论

struct BlogComment: Decodable, Identifiable, Hashable {
    let id: Int64
    let postID: Int64?
    let momentID: Int64?
    let projectID: Int64?
    let parentID: Int64
    let author: String
    let email: String
    let website: String
    let content: String
    let status: String
    let isPrivate: Bool
    let notify: Bool
    let ipText: String
    let ipLocation: String
    let userAgent: String
    let uaLable: String
    let isAI: Bool
    let isOwner: Bool
    let isPicked: Bool
    let createdAt: String
    let replyTo: String?
    let postTitle: String?
    let momentText: String?

    enum CodingKeys: String, CodingKey {
        case id, author, email, website, content, status, notify
        case postID = "post_id"
        case momentID = "moment_id"
        case projectID = "project_id"
        case parentID = "parent_id"
        case isPrivate = "private"
        case ipText = "ip_text"
        case ipLocation = "ip_location"
        case userAgent = "user_agent"
        case uaLable = "ua_label"
        case isAI = "is_ai"
        case isOwner = "is_owner"
        case isPicked = "is_picked"
        case createdAt = "created_at"
        case replyTo = "reply_to"
        case postTitle = "post_title"
        case momentText = "moment_text"
    }

    var statusLabel: String {
        switch status {
        case "approved": return "已通过"
        case "pending": return "待审核"
        case "rejected": return "已拒绝"
        default: return status
        }
    }

    var contextTitle: String {
        if let title = postTitle, !title.isEmpty { return "文章 · \(title)" }
        if let text = momentText, !text.isEmpty { return "瞬间 · \(text)" }
        return "独立评论"
    }

    var contactLine: String {
        var parts: [String] = []
        if !email.isEmpty { parts.append(email) }
        if !uaLable.isEmpty { parts.append(uaLable) }
        if !ipLocation.isEmpty { parts.append("IP 属地 \(ipLocation)") }
        return parts.joined(separator: " · ")
    }
}

struct CommentListResponse: Decodable {
    let items: [BlogComment]
    let total: Int
    let page: Int?
}

struct CommentStatusRequest: Encodable {
    let status: String
}

struct CommentReplyRequest: Encodable {
    let content: String
}

struct CommentReplyResponse: Decodable {
    let id: Int64
}

struct CommentFlagsRequest: Encodable {
    let picked: Bool
    let privateFlag: Bool

    enum CodingKeys: String, CodingKey {
        case picked
        case privateFlag = "private"
    }
}

// MARK: - 设置

struct SettingGroup: Decodable, Identifiable, Hashable {
    let key: String
    let name: String
    let icon: String
    let intro: String
    var id: String { key }
}

struct SettingOption: Decodable, Hashable {
    let value: String
    let label: String
}

struct SettingField: Decodable, Identifiable, Hashable {
    let key: String
    let label: String
    let group: String
    let type: String
    let defaultValue: String
    let help: String?
    let options: [SettingOption]?
    let wide: Bool?

    var id: String { key }

    enum CodingKeys: String, CodingKey {
        case key, label, group, type, help, options, wide
        case defaultValue = "default"
    }
}

struct SettingsResponse: Decodable {
    let values: [String: String]
}

struct SchemaResponse: Decodable {
    let groups: [SettingGroup]
    let fields: [SettingField]
}

struct SettingsSaveResponse: Decodable {
    let message: String?
    let saved: Int?
}

// MARK: - 仪表盘

struct DashboardResponse: Decodable {
    let stats: DashboardStats
    let comments: DashboardCommentStats
}

struct DashboardStats: Decodable {
    let posts: Int
    let categories: Int
    let tags: Int
    let comments: Int
    let pending: Int
    let projects: Int
    let links: Int
    let moments: Int
    let views: Int64
    let words: Int64
}

struct DashboardCommentStats: Decodable {
    let approved: Int
    let pending: Int
    let today: Int
    let total: Int
}

// MARK: - 通行密钥（WebAuthn 增量接口）

struct WebAuthnStatusResponse: Decodable {
    let supported: Bool
    let rpID: String?
    let reason: String?

    enum CodingKeys: String, CodingKey {
        case supported, reason
        case rpID = "rp_id"
    }
}

struct WebAuthnPublicKeyOptions: Decodable {
    let challenge: String
    let rpID: String?
    let rp: WebAuthnRelyingParty?
    let user: WebAuthnUserEntity?
    let allowCredentials: [WebAuthnCredentialDescriptor]?
    let excludeCredentials: [WebAuthnCredentialDescriptor]?
    let timeout: Int?

    enum CodingKeys: String, CodingKey {
        case challenge, rp, user, timeout
        case rpID = "rpId"
        case allowCredentials = "allowCredentials"
        case excludeCredentials = "excludeCredentials"
    }
}

struct WebAuthnRelyingParty: Decodable {
    let id: String
    let name: String?
}

struct WebAuthnUserEntity: Decodable {
    let id: String
    let name: String?
    let displayName: String?
}

struct WebAuthnCredentialDescriptor: Decodable {
    let type: String
    let id: String
    let transports: [String]?
}

struct WebAuthnOptionsResponse: Decodable {
    let flowID: String
    let publicKey: WebAuthnPublicKeyOptions

    enum CodingKeys: String, CodingKey {
        case publicKey
        case flowID = "flow_id"
    }
}

struct WebAuthnCredentialResponsePayload: Encodable {
    let clientDataJSON: String
    let attestationObject: String?
    let authenticatorData: String?
    let signature: String?
    let userHandle: String?
}

struct WebAuthnCredentialPayload: Encodable {
    let id: String
    let rawID: String
    let type: String
    let response: WebAuthnCredentialResponsePayload

    enum CodingKeys: String, CodingKey {
        case id, type, response
        case rawID = "rawId"
    }
}

struct WebAuthnVerifyRequest: Encodable {
    let flowID: String
    let name: String?
    let credential: WebAuthnCredentialPayload

    enum CodingKeys: String, CodingKey {
        case flowID = "flow_id"
        case name, credential
    }
}

struct WebAuthnCredentialItem: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let createdAt: String
    let lastUsedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name
        case createdAt = "created_at"
        case lastUsedAt = "last_used_at"
    }
}

struct WebAuthnCredentialListResponse: Decodable {
    let items: [WebAuthnCredentialItem]
}

struct WebAuthnRegisterVerifyResponse: Decodable {
    let id: String
    let name: String?
    let message: String?
}
