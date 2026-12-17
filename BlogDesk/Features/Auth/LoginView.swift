import SwiftUI
import UIKit

struct LoginView: View {
    @EnvironmentObject private var app: AppSession
    @StateObject private var passkey = PasskeyCoordinator()

    @State private var siteURL = ""
    @State private var adminPath = "admin"
    @State private var username = ""
    @State private var password = ""
    @State private var code = ""
    @State private var captchaNonce = ""
    @State private var captchaAnswer = ""
    @State private var captchaImage: UIImage?
    @State private var isLoadingCaptcha = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var infoMessage: String?
    @State private var showAdvanced = false
    @State private var webAuthnSupported: Bool?
    @State private var webAuthnReason: String?

    var body: some View {
        ZStack {
            PaperBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if let notice = displayError {
                        ErrorBanner(message: notice) {
                            errorMessage = nil
                            app.loginNotice = nil
                        }
                    }
                    if let infoMessage {
                        SuccessBanner(message: infoMessage)
                    }
                    serverCard
                    passkeyCard
                    divider
                    passwordCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 32)
                .padding(.bottom, 40)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .task {
            let prefs = ServerPreferences.load()
            if siteURL.isEmpty { siteURL = prefs.siteURL }
            if adminPath == "admin" { adminPath = normalizeAdminPath(prefs.adminPath) }
            if siteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                webAuthnSupported = false
                webAuthnReason = "填写站点地址后检测通行密钥能力。"
            }
        }
        .task(id: connectionKey) {
            guard !siteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                webAuthnSupported = false
                webAuthnReason = "填写站点地址后检测通行密钥能力。"
                return
            }
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            await prepareConnection()
        }
    }

    private var displayError: String? {
        if let errorMessage, !errorMessage.isEmpty { return errorMessage }
        if let notice = app.loginNotice, !notice.isEmpty { return notice }
        return nil
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            BrandMark(size: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text("墨台")
                    .font(BlogFont.display)
                    .foregroundColor(.ink)
                Text("日常写作 · 评论回复 · 站点设置")
                    .font(BlogFont.small)
                    .foregroundColor(.inkSecondary)
            }
        }
        .padding(.bottom, 4)
    }

    private var serverCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            FormLabel(title: "博客站点", help: "仅允许 HTTPS 地址；自签证书请先在系统信任")
            TextInputBox(placeholder: "https://blog.example.com", text: $siteURL)
                .keyboardType(.URL)
                .textContentType(.URL)
                .onSubmit {
                    Task { await prepareConnection() }
                }
            DisclosureGroup(isExpanded: $showAdvanced) {
                VStack(alignment: .leading, spacing: 8) {
                    FormLabel(title: "后台路径", help: "对应后台设置中的「后台入口路径」，默认为 admin")
                    TextInputBox(placeholder: "admin", text: $adminPath)
                }
                .padding(.top, 8)
            } label: {
                Text("高级设置")
                    .font(BlogFont.small)
                    .foregroundColor(.inkSecondary)
                    .frame(minHeight: 44, alignment: .leading)
            }
            .tint(.inkSecondary)
        }
        .card()
    }

    private var passkeyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "key.horizontal.fill")
                    .foregroundColor(.cinnabar)
                Text("通行密钥")
                    .font(BlogFont.section)
                    .foregroundColor(.ink)
                Spacer()
                if webAuthnSupported == nil {
                    ProgressView().scaleEffect(0.8)
                }
            }
            switch webAuthnSupported {
            case .some(true):
                Text("使用本机 Face ID / Touch ID 绑定的通行密钥直接登录。")
                    .font(BlogFont.small)
                    .foregroundColor(.inkSecondary)
                PrimaryActionButton(
                    title: "使用通行密钥登录",
                    systemImage: "person.badge.key.fill",
                    isLoading: isSubmitting && passkeyButtonActive,
                    disabled: isSubmitting
                ) {
                    submitPasskeyLogin()
                }
            case .some(false):
                Text(webAuthnReason ?? "当前服务器未启用通行密钥登录。")
                    .font(BlogFont.small)
                    .foregroundColor(.inkSecondary)
                Text("通行密钥需要在后台 HTTPS 域名下配置关联文件，并使用带增量接口的后端；下方账号密码登录始终可用。")
                    .font(BlogFont.caption)
                    .foregroundColor(.inkSecondary)
            case .none:
                Text("正在检测服务器是否支持通行密钥…")
                    .font(BlogFont.small)
                    .foregroundColor(.inkSecondary)
            }
        }
        .card()
    }

    private var divider: some View {
        HStack(spacing: 12) {
            Rectangle().fill(Color.hairline).frame(height: 1)
            Text("或使用账号密码")
                .font(BlogFont.caption)
                .foregroundColor(.inkSecondary)
                .fixedSize()
            Rectangle().fill(Color.hairline).frame(height: 1)
        }
    }

    private var passwordCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            FormLabel(title: "管理员账号")
            TextInputBox(placeholder: "用户名", text: $username)
                .textContentType(.username)
            TextInputBox(placeholder: "密码", text: $password, secure: true)
                .textContentType(.password)
                .onSubmit {
                    Task { await getCaptchaIfNeeded() }
                }
            VStack(alignment: .leading, spacing: 8) {
                FormLabel(title: "登录验证码", help: "后台默认开启；按图填写，若已关闭可留空")
                HStack(spacing: 10) {
                    captchaPreview
                    Button {
                        Task { await loadCaptcha() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.ink)
                            .frame(width: 44, height: 46)
                            .background(Color.paper)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.hairline, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoadingCaptcha)
                    .accessibilityLabel("刷新验证码")
                    TextInputBox(placeholder: "答案", text: $captchaAnswer)
                        .keyboardType(.numbersAndPunctuation)
                }
            }
            FormLabel(title: "动态验证码 / 恢复码", help: "已开启 TOTP 双因子时填写，未开启可留空")
            TextInputBox(placeholder: "6 位动态码或 XXXX-XXXX 恢复码", text: $code)
                .keyboardType(.asciiCapable)
                .textContentType(.oneTimeCode)
            PrimaryActionButton(
                title: "登录后台",
                systemImage: "arrow.right.circle.fill",
                isLoading: isSubmitting && !passkeyButtonActive,
                disabled: isSubmitting
            ) {
                submitPasswordLogin()
            }
            Text("会话令牌只保存在本机 Keychain，不写入偏好设置；网络层强制 HTTPS。")
                .font(BlogFont.caption)
                .foregroundColor(.inkSecondary)
        }
        .card()
    }

    private var captchaPreview: some View {
        ZStack {
            if let captchaImage {
                Image(uiImage: captchaImage)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .padding(2)
            } else if isLoadingCaptcha {
                ProgressView().scaleEffect(0.7)
            } else {
                Text("点右侧刷新")
                    .font(BlogFont.caption)
                    .foregroundColor(.inkSecondary)
            }
        }
        .frame(width: 118, height: 46)
        .background(Color.paper)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.hairline, lineWidth: 1)
        )
    }

    private var passkeyButtonActive: Bool {
        webAuthnSupported == true
    }

    private var connectionKey: String {
        "\(siteURL)|\(adminPath)"
    }

    // MARK: - 行为

    private func currentServer() throws -> (site: String, path: String) {
        let site = siteURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !site.isEmpty else {
            throw APIError.invalidConfiguration("请先填写博客站点地址")
        }
        let normalizedSite = try ServerURL.normalize(site)
        let path = normalizeAdminPath(adminPath)
        return (normalizedSite, path)
    }

    private func prepareConnection() async {
        guard !siteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            webAuthnSupported = nil
            webAuthnReason = "填写站点地址后检测通行密钥能力"
            return
        }
        await loadCaptcha()
        await probeWebAuthn()
    }

    private func getCaptchaIfNeeded() async {
        if captchaNonce.isEmpty {
            await loadCaptcha()
        }
    }

    private func loadCaptcha() async {
        guard !isLoadingCaptcha else { return }
        do {
            let server = try currentServer()
            isLoadingCaptcha = true
            let client = try APIClient(siteURL: server.site, adminPath: server.path)
            let captcha = try await client.fetchCaptcha()
            captchaNonce = captcha.nonce
            captchaAnswer = ""
            captchaImage = decodeDataURL(captcha.image)
            isLoadingCaptcha = false
        } catch {
            isLoadingCaptcha = false
            captchaImage = nil
            captchaNonce = ""
        }
    }

    private func probeWebAuthn() async {
        do {
            let server = try currentServer()
            let client = try APIClient(siteURL: server.site, adminPath: server.path)
            let status = try await client.fetchWebAuthnStatus()
            if status.supported {
                webAuthnSupported = true
                webAuthnReason = nil
            } else {
                webAuthnSupported = false
                webAuthnReason = status.reason ?? "服务器暂不支持通行密钥登录。"
            }
        } catch let error as APIError where error.isNotFound {
            webAuthnSupported = false
            webAuthnReason = "当前后端尚未提供通行密钥接口，请使用账号密码登录。"
        } catch {
            webAuthnSupported = false
            webAuthnReason = error.localizedDescription
        }
    }

    private func decodeDataURL(_ raw: String) -> UIImage? {
        guard let comma = raw.firstIndex(of: ",") else { return nil }
        let encoded = String(raw[raw.index(after: comma)...])
        guard let data = Data(base64Encoded: encoded) else { return nil }
        return UIImage(data: data)
    }

    private func submitPasswordLogin() {
        guard !isSubmitting else { return }
        errorMessage = nil
        infoMessage = nil
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !password.isEmpty else {
            errorMessage = "请填写用户名和密码"
            return
        }
        let site = siteURL
        let path = adminPath
        let totp = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let nonce = captchaNonce
        let answer = captchaAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        isSubmitting = true
        Task {
            do {
                try await app.login(
                    siteURL: site,
                    adminPath: path,
                    username: name,
                    password: password,
                    code: totp,
                    captchaNonce: nonce,
                    captchaAnswer: answer
                )
            } catch let error as APIError {
                errorMessage = error.errorDescription
                if error.needsTOTP {
                    infoMessage = "该账号已开启双因子，请填写 6 位动态验证码或恢复码后重新登录。"
                }
                await loadCaptcha()
            } catch {
                errorMessage = error.localizedDescription
                await loadCaptcha()
            }
            isSubmitting = false
        }
    }

    private func submitPasskeyLogin() {
        guard !isSubmitting else { return }
        errorMessage = nil
        infoMessage = nil
        isSubmitting = true
        Task {
            do {
                let server = try currentServer()
                let client = try APIClient(siteURL: server.site, adminPath: server.path)
                let options = try await client.webAuthnLoginOptions()
                guard let rpID = options.publicKey.rpID ?? options.publicKey.rp?.id,
                      let challenge = Base64URL.decode(options.publicKey.challenge) else {
                    throw APIError.server(status: 400, message: "服务器返回的通行密钥参数不完整", needsTOTP: false)
                }
                let allowedIDs = (options.publicKey.allowCredentials ?? []).compactMap { Base64URL.decode($0.id) }
                let assertion = try await passkey.assert(
                    challenge: challenge,
                    rpID: rpID,
                    allowCredentials: allowedIDs
                )
                let result = try await client.webAuthnLoginVerify(
                    flowID: options.flowID,
                    credential: assertion.credentialPayload()
                )
                app.adoptLogin(result: result, siteURL: server.site, adminPath: server.path)
            } catch let error as APIError {
                errorMessage = error.errorDescription
            } catch let error as PasskeyError {
                if case .cancelled = error {
                    infoMessage = nil
                } else {
                    errorMessage = error.errorDescription
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isSubmitting = false
        }
    }
}
