import XCTest

final class BlogDeskUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func waitForRootScreen(_ app: XCUIApplication, timeout: TimeInterval = 20) -> Bool {
        let loginMarker = app.staticTexts["博客站点"]
        let tabBar = app.tabBars.firstMatch
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if loginMarker.exists || tabBar.exists { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return false
    }

    private func button(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func testLaunchRootScreenAndScreenshot() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(waitForRootScreen(app), "应用启动后既没有出现登录页，也没有出现主 Tab 界面")
        attachScreenshot(named: "01-root")

        if app.staticTexts["博客站点"].exists {
            XCTAssertTrue(app.staticTexts["墨台"].exists)
            XCTAssertTrue(app.staticTexts["通行密钥"].exists)
            XCTAssertTrue(button(containing: "登录后台", in: app).exists)
        } else {
            for tab in ["文章", "评论", "设置", "我的"] {
                XCTAssertTrue(
                    button(containing: tab, in: app).exists,
                    "主界面缺少 Tab: \(tab)"
                )
            }
        }
    }

    func testLoginScreenElementsWhenLoggedOut() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(waitForRootScreen(app), "应用启动超时")

        guard app.staticTexts["博客站点"].exists else {
            throw XCTSkip("当前模拟器已有登录会话，跳过登录页元素断言；请用全新模拟器或清除 App 会话后重跑。")
        }

        XCTAssertTrue(app.staticTexts["墨台"].exists)
        XCTAssertTrue(app.staticTexts["博客站点"].exists)
        XCTAssertTrue(app.staticTexts["通行密钥"].exists)
        XCTAssertTrue(app.staticTexts["管理员账号"].exists)
        XCTAssertTrue(button(containing: "登录后台", in: app).exists)
        attachScreenshot(named: "02-login-screen")
    }
}
