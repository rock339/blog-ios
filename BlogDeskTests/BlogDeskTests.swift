import XCTest
@testable import BlogDesk

final class BlogDeskTests: XCTestCase {

    // MARK: - ServerURL

    func testServerURLAddsHTTPSAndNormalizesPath() throws {
        XCTAssertEqual(try ServerURL.normalize("blog.example.com"), "https://blog.example.com")
        XCTAssertEqual(
            try ServerURL.normalize("  https://blog.example.com/admin/?from=ios#top  "),
            "https://blog.example.com/admin"
        )
    }

    func testServerURLRejectsRemotePlainHTTP() {
        XCTAssertThrowsError(try ServerURL.normalize("http://blog.example.com")) { error in
            XCTAssertEqual(error as? APIError, .insecureConnection)
        }
    }

    func testServerURLRejectsEmptyInput() {
        XCTAssertThrowsError(try ServerURL.normalize("   ")) { error in
            XCTAssertEqual(error as? APIError, APIError.invalidConfiguration("请输入站点地址"))
        }
    }

    // MARK: - APIError 与 APIClient 初始化

    func testAPIErrorFlags() {
        let totp = APIError.server(status: 401, message: "need totp", needsTOTP: true)
        XCTAssertTrue(totp.needsTOTP)
        XCTAssertTrue(totp.isUnauthorized)
        XCTAssertFalse(totp.isNotFound)

        let missing = APIError.server(status: 404, message: "not found", needsTOTP: false)
        XCTAssertTrue(missing.isNotFound)
        XCTAssertFalse(missing.isUnauthorized)
    }

    func testAPIClientAcceptsStandardAdminPath() throws {
        _ = try APIClient(siteURL: "https://blog.example.com", adminPath: "/admin/")
    }

    func testAPIClientRejectsTraversalAdminPath() {
        XCTAssertThrowsError(try APIClient(siteURL: "https://blog.example.com", adminPath: "../admin")) { error in
            XCTAssertEqual(error as? APIError, APIError.invalidConfiguration("后台路径格式不正确"))
        }
    }

    // MARK: - 格式化与工具

    func testBase64URLRoundTripWithoutPadding() {
        let source = Data([0xfb, 0xff, 0xfe, 0x00, 0x01, 0x02])
        let encoded = Base64URL.encode(source)
        XCTAssertFalse(encoded.contains("+"))
        XCTAssertFalse(encoded.contains("/"))
        XCTAssertFalse(encoded.contains("="))
        XCTAssertEqual(Base64URL.decode(encoded), source)
    }

    func testParseTagsDeduplicatesAndTrims() {
        let tags = parseTags("Swift，iOS, #Swift\n 博客 ,, 日本語#")
        XCTAssertEqual(tags, ["Swift", "iOS", "博客", "日本語"])
    }

    func testNormalizeAdminPath() {
        XCTAssertEqual(normalizeAdminPath("  /console/  "), "console")
        XCTAssertEqual(normalizeAdminPath("///"), "admin")
        XCTAssertEqual(normalizeAdminPath(""), "admin")
    }

    func testStatusMeta() {
        XCTAssertEqual(StatusMeta.postLabel("published"), "已发布")
        XCTAssertEqual(StatusMeta.postLabel("draft"), "草稿")
        XCTAssertEqual(StatusMeta.postLabel("hidden"), "隐藏")
        XCTAssertEqual(StatusMeta.postLabel("custom"), "custom")
    }

    func testFormatParsingAndDisplay() {
        XCTAssertNotNil(BlogFormat.parse("2026-12-18 09:30:00"))
        XCTAssertNil(BlogFormat.parse("   "))
        XCTAssertEqual(BlogFormat.day("2026-12-18 09:30:00"), "2026-12-18")
        XCTAssertEqual(BlogFormat.day("not-a-date"), "—")
    }

    // MARK: - 模型解码

    func testSessionInfoDecodesSnakeCaseFields() throws {
        let json = Data("""
        {"authenticated":true,"username":"admin","csrf":"tok","site":"墨台","version":"1.2.3","totp_enabled":true,"recovery_left":4}
        """.utf8)
        let info = try JSONDecoder().decode(SessionInfo.self, from: json)
        XCTAssertTrue(info.authenticated)
        XCTAssertEqual(info.username, "admin")
        XCTAssertEqual(info.totpEnabled, true)
        XCTAssertEqual(info.recoveryLeft, 4)
    }

    func testBlogPostDecodes() throws {
        let json = Data("""
        {"id":7,"title":"标题","slug":"hello","content":"正文","excerpt":"摘要","tags":["Swift"],"cover":"","read_time":2,"views":10,"status":"published","featured":true,"allow_comment":true,"category_id":3,"category_name":"技术","category_slug":"tech","created_at":"2026-12-18 09:30:00","updated_at":"2026-12-18 10:00:00","comment_count":5}
        """.utf8)
        let post = try JSONDecoder().decode(BlogPost.self, from: json)
        XCTAssertEqual(post.id, 7)
        XCTAssertEqual(post.readTime, 2)
        XCTAssertEqual(post.categoryID, 3)
        XCTAssertEqual(post.commentCount, 5)
        XCTAssertTrue(post.allowComment)
    }

    func testBlogCommentDecodesAndHelpers() throws {
        let json = Data("""
        {"id":9,"parent_id":0,"author":"读者","email":"a@example.com","website":"","content":"不错","status":"pending","private":false,"notify":false,"ip_text":"","ip_location":"上海","user_agent":"","ua_label":"Safari","is_ai":false,"is_owner":false,"is_picked":true,"created_at":"2026-12-18 09:30:00","post_title":"标题"}
        """.utf8)
        let comment = try JSONDecoder().decode(BlogComment.self, from: json)
        XCTAssertEqual(comment.statusLabel, "待审核")
        XCTAssertEqual(comment.contextTitle, "文章 · 标题")
        XCTAssertEqual(comment.contactLine, "a@example.com · Safari · IP 属地 上海")
        XCTAssertFalse(comment.isPrivate)
        XCTAssertTrue(comment.isPicked)
    }

    func testStoredSessionCodableRoundTrip() throws {
        let session = StoredSession(
            siteURL: "https://blog.example.com",
            adminPath: "admin",
            cookie: "cookie-value",
            csrf: "csrf-value",
            username: "admin",
            totpEnabled: true,
            siteName: "墨台",
            version: "1.0"
        )
        let data = try JSONEncoder().encode(session)
        XCTAssertEqual(try JSONDecoder().decode(StoredSession.self, from: data), session)
    }
}

#if DEBUG
final class BlogDeskDebugTests: XCTestCase {

    func testServerURLAllowsLoopbackHTTPInDebug() throws {
        XCTAssertEqual(try ServerURL.normalize("http://127.0.0.1:8090"), "http://127.0.0.1:8090")
        XCTAssertEqual(try ServerURL.normalize("http://localhost:8090/"), "http://localhost:8090")
    }
}
#endif
