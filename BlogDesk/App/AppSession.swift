import Foundation
import SwiftUI

enum AppPhase: Equatable {
    case checking
    case loggedOut
    case loggedIn
}

struct AccountProfile: Equatable {
    let username: String
    let siteName: String
    let version: String
    let totpEnabled: Bool
    let siteURL: String
    let adminPath: String
}

@MainActor
final class AppSession: ObservableObject {
    @Published var phase: AppPhase = .checking
    @Published var profile: AccountProfile?
    @Published var loginNotice: String?
    private(set) var client: APIClient?

    private var didBootstrap = false

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true

        guard let stored = KeychainStore.load() else {
            phase = .loggedOut
            return
        }
        guard let client = try? APIClient(
            siteURL: stored.siteURL,
            adminPath: stored.adminPath,
            cookie: stored.cookie,
            csrf: stored.csrf
        ) else {
            KeychainStore.delete()
            phase = .loggedOut
            return
        }
        self.client = client
        wire(client)
        ServerPreferences.save(siteURL: stored.siteURL, adminPath: stored.adminPath)

        do {
            let info = try await client.fetchSession()
            if info.authenticated, let username = info.username {
                let updated = StoredSession(
                    siteURL: stored.siteURL,
                    adminPath: stored.adminPath,
                    cookie: stored.cookie,
                    csrf: info.csrf ?? stored.csrf,
                    username: username,
                    totpEnabled: info.totpEnabled ?? stored.totpEnabled,
                    siteName: info.site ?? stored.siteName,
                    version: info.version ?? stored.version
                )
                applyStoredSession(updated)
            } else {
                clearSession(notice: nil)
            }
        } catch let error as APIError where error.isUnauthorized {
            clearSession(notice: "登录已过期，请重新登录")
        } catch {
            // 离线时保留本地会话，进入主界面后由各页面重试
            profile = AccountProfile(
                username: stored.username,
                siteName: stored.siteName ?? "我的博客",
                version: stored.version ?? "",
                totpEnabled: stored.totpEnabled,
                siteURL: stored.siteURL,
                adminPath: stored.adminPath
            )
            phase = .loggedIn
        }
    }

    func login(
        siteURL: String,
        adminPath: String,
        username: String,
        password: String,
        code: String,
        captchaNonce: String,
        captchaAnswer: String
    ) async throws {
        let normalizedSite = try ServerURL.normalize(siteURL)
        let normalizedPath = normalizeAdminPath(adminPath)
        let temporary = try APIClient(siteURL: normalizedSite, adminPath: normalizedPath)
        let result = try await temporary.login(
            username: username,
            password: password,
            code: code,
            captchaNonce: captchaNonce,
            captchaAnswer: captchaAnswer
        )
        adoptLogin(result: result, siteURL: normalizedSite, adminPath: normalizedPath)
    }

    func adoptLogin(result: LoginSessionResult, siteURL: String, adminPath: String) {
        let stored = StoredSession(
            siteURL: siteURL,
            adminPath: adminPath,
            cookie: result.cookie,
            csrf: result.csrf,
            username: result.username,
            totpEnabled: false,
            siteName: nil,
            version: nil
        )
        ServerPreferences.save(siteURL: siteURL, adminPath: adminPath)
        applyStoredSession(stored)
        loginNotice = nil
    }

    func refreshSession() async {
        guard let stored = KeychainStore.load(), let current = client else { return }
        do {
            let info = try await current.fetchSession()
            guard info.authenticated, let username = info.username else {
                clearSession(notice: "登录已过期，请重新登录")
                return
            }
            let updated = StoredSession(
                siteURL: stored.siteURL,
                adminPath: stored.adminPath,
                cookie: stored.cookie,
                csrf: info.csrf ?? stored.csrf,
                username: username,
                totpEnabled: info.totpEnabled ?? stored.totpEnabled,
                siteName: info.site ?? stored.siteName,
                version: info.version ?? stored.version
            )
            applyStoredSession(updated)
        } catch let error as APIError where error.isUnauthorized {
            clearSession(notice: "登录已过期，请重新登录")
        } catch {
            // 保留当前状态，页面自行提示离线错误
        }
    }

    func logout() async {
        if let client {
            try? await client.logout()
        }
        clearSession(notice: nil)
    }

    func handleExpired() {
        guard phase == .loggedIn else { return }
        clearSession(notice: "登录已过期，请重新登录")
    }

    private func applyStoredSession(_ stored: StoredSession) {
        KeychainStore.save(stored)
        ServerPreferences.save(siteURL: stored.siteURL, adminPath: stored.adminPath)
        guard let newClient = try? APIClient(
            siteURL: stored.siteURL,
            adminPath: stored.adminPath,
            cookie: stored.cookie,
            csrf: stored.csrf
        ) else {
            clearSession(notice: "本地会话配置无效，请重新登录")
            return
        }
        client = newClient
        wire(newClient)
        profile = AccountProfile(
            username: stored.username,
            siteName: stored.siteName ?? "我的博客",
            version: stored.version ?? "",
            totpEnabled: stored.totpEnabled,
            siteURL: stored.siteURL,
            adminPath: stored.adminPath
        )
        phase = .loggedIn
    }

    private func clearSession(notice: String?) {
        KeychainStore.delete()
        client = nil
        profile = nil
        loginNotice = notice
        phase = .loggedOut
    }

    private func wire(_ client: APIClient) {
        client.onUnauthorized = { [weak self] in
            Task { @MainActor in
                self?.handleExpired()
            }
        }
    }
}
