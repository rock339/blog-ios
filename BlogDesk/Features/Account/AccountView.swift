import SwiftUI

private enum WebAuthnState: Equatable {
    case loading
    case supported(String)
    case unsupported(String)
}

struct AccountView: View {
    @EnvironmentObject private var app: AppSession
    @StateObject private var passkey = PasskeyCoordinator()

    @State private var dashboard: DashboardResponse?
    @State private var webAuthnState: WebAuthnState = .loading
    @State private var credentials: [WebAuthnCredentialItem] = []
    @State private var isLoading = false
    @State private var isLoadingCredentials = false
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var successMessage: String?

    @State private var showAddPasskey = false
    @State private var passkeyName = ""
    @State private var isRegistering = false
    @State private var sheetError: String?

    @State private var pendingDeleteCredential: WebAuthnCredentialItem?
    @State private var showLogoutConfirm = false

    private let statColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(
                            title: "我的",
                            subtitle: app.profile.map { "\($0.siteName) · \($0.username)" } ?? "账号与会话"
                        )
                        if let errorMessage {
                            ErrorBanner(message: errorMessage) {
                                self.errorMessage = nil
                            }
                        }
                        if let successMessage {
                            SuccessBanner(message: successMessage)
                        }
                        profileCard
                        if let dashboard {
                            statsCard(dashboard)
                        }
                        securityCard
                        sessionCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
                .refreshable {
                    await refreshAll()
                }
            }
            .navigationTitle("我的")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await refreshAll() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .disabled(isLoading)
                    .accessibilityLabel("刷新")
                }
            }
            .task {
                await refreshAll()
            }
            .sheet(isPresented: $showAddPasskey) {
                addPasskeySheet
            }
            .confirmationDialog(
                "删除通行密钥",
                isPresented: Binding(
                    get: { pendingDeleteCredential != nil },
                    set: { if !$0 { pendingDeleteCredential = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    if let item = pendingDeleteCredential {
                        pendingDeleteCredential = nil
                        Task { await deleteCredential(item) }
                    }
                }
                Button("取消", role: .cancel) {
                    pendingDeleteCredential = nil
                }
            } message: {
                Text(pendingDeleteCredential.map { "删除「\($0.name)」后将无法再用它登录，账号密码与其他通行密钥不受影响。" } ?? "")
            }
            .confirmationDialog(
                "退出当前会话？",
                isPresented: $showLogoutConfirm,
                titleVisibility: .visible
            ) {
                Button("退出登录", role: .destructive) {
                    Task { await app.logout() }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将清除本机 Keychain 中的会话令牌。")
            }
        }
    }

    private var profileCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                BrandMark(size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.profile?.siteName ?? "我的博客")
                        .font(BlogFont.section)
                        .foregroundColor(.ink)
                    HStack(spacing: 8) {
                        Text(app.profile?.username ?? "admin")
                            .font(BlogFont.small)
                            .foregroundColor(.inkSecondary)
                        if let version = app.profile?.version, !version.isEmpty {
                            Text("v\(version)")
                                .font(BlogFont.caption)
                                .foregroundColor(.inkSecondary)
                        }
                    }
                }
                Spacer()
                if isLoading {
                    ProgressView()
                }
            }
            Rectangle().fill(Color.hairline).frame(height: 1)
            detailRow(label: "站点地址", value: app.profile?.siteURL ?? "—")
            detailRow(label: "后台路径", value: "/\(app.profile?.adminPath ?? "admin")")
            HStack(spacing: 8) {
                StatusBadge(
                    text: (app.profile?.totpEnabled ?? false) ? "双因子已开启" : "双因子未开启",
                    color: (app.profile?.totpEnabled ?? false) ? .moss : .inkSecondary
                )
                StatusBadge(text: "会话已加密存储", color: .moss)
            }
        }
        .card()
    }

    private func statsCard(_ data: DashboardResponse) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            FormLabel(title: "内容概览", help: "来自后台仪表盘接口")
            LazyVGrid(columns: statColumns, spacing: 10) {
                statCell(title: "已发布文章", value: "\(data.stats.posts)", icon: "doc.text.fill")
                statCell(title: "评论总数", value: "\(data.stats.comments)", icon: "bubble.left.and.bubble.right.fill")
                statCell(title: "待审核评论", value: "\(data.comments.pending)", icon: "clock.badge.exclamationmark.fill")
                statCell(title: "今日评论", value: "\(data.comments.today)", icon: "calendar.badge.clock")
            }
        }
        .card()
    }

    private func statCell(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.cinnabar)
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundColor(.ink)
            Text(title)
                .font(BlogFont.caption)
                .foregroundColor(.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.paper)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.hairline, lineWidth: 1)
        )
    }

    private var securityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "key.horizontal.fill")
                    .foregroundColor(.cinnabar)
                Text("登录与安全")
                    .font(BlogFont.section)
                    .foregroundColor(.ink)
            }
            switch webAuthnState {
            case .loading:
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.8)
                    Text("正在检测通行密钥能力…")
                        .font(BlogFont.small)
                        .foregroundColor(.inkSecondary)
                }
            case .unsupported(let reason):
                Text("通行密钥（Passkey）")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.ink)
                Text(reason)
                    .font(BlogFont.small)
                    .foregroundColor(.inkSecondary)
                Text("说明：需要站点地址为 HTTPS 域名、后端包含 /api/webauthn/* 增量接口，并在服务端部署 apple-app-site-association 文件。")
                    .font(BlogFont.caption)
                    .foregroundColor(.inkSecondary)
            case .supported(_):
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("已绑定通行密钥")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.ink)
                        Text(credentials.isEmpty ? "尚未绑定，添加后可在登录页用 Face ID / Touch ID 登录" : "共 \(credentials.count) 个，可用于免密码登录")
                            .font(BlogFont.caption)
                            .foregroundColor(.inkSecondary)
                    }
                    Spacer()
                    if isLoadingCredentials {
                        ProgressView().scaleEffect(0.8)
                    }
                }
                if !credentials.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(credentials.enumerated()), id: \.element.id) { index, item in
                            credentialRow(item)
                            if index < credentials.count - 1 {
                                Rectangle().fill(Color.hairline).frame(height: 1)
                            }
                        }
                    }
                }
                SecondaryActionButton(
                    title: "添加通行密钥",
                    systemImage: "plus.circle.fill"
                ) {
                    passkeyName = "我的 iPhone"
                    sheetError = nil
                    showAddPasskey = true
                }
                Text("首次绑定需先使用账号密码登录；绑定后登录页的通行密钥入口即可直接登录。")
                    .font(BlogFont.caption)
                    .foregroundColor(.inkSecondary)
            }
        }
        .card()
    }

    private func credentialRow(_ item: WebAuthnCredentialItem) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "key.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.inkSecondary)
                .frame(width: 32, height: 32)
                .background(Color.paper)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name.isEmpty ? "通行密钥" : item.name)
                    .font(BlogFont.body)
                    .foregroundColor(.ink)
                Text(credentialMeta(item))
                    .font(BlogFont.caption)
                    .foregroundColor(.inkSecondary)
            }
            Spacer()
            Button {
                pendingDeleteCredential = item
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.cinnabar)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isWorking)
            .accessibilityLabel("删除通行密钥 \(item.name)")
        }
        .padding(.vertical, 6)
    }

    private func credentialMeta(_ item: WebAuthnCredentialItem) -> String {
        var parts: [String] = []
        if !item.createdAt.isEmpty {
            parts.append("添加于 \(BlogFormat.day(item.createdAt))")
        }
        if !item.lastUsedAt.isEmpty {
            parts.append("最近使用 \(BlogFormat.relative(item.lastUsedAt))")
        } else {
            parts.append("尚未使用")
        }
        return parts.joined(separator: " · ")
    }

    private var sessionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            FormLabel(title: "当前会话", help: "会话 Cookie 存放于本机 Keychain，仅通过 HTTPS 发送")
            detailRow(label: "登录账号", value: app.profile?.username ?? "—")
            detailRow(label: "会话方式", value: "qv_session Cookie + X-CSRF-Token")
            SecondaryActionButton(title: "刷新会话信息", systemImage: "arrow.triangle.2.circlepath") {
                Task { await refreshAll() }
            }
            Button {
                showLogoutConfirm = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                    Text("退出登录")
                }
            }
            .buttonStyle(DestructiveButtonStyle())
        }
        .card()
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(BlogFont.caption)
                .foregroundColor(.inkSecondary)
                .frame(width: 68, alignment: .leading)
            Text(value)
                .font(BlogFont.small)
                .foregroundColor(.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var addPasskeySheet: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let sheetError {
                            ErrorBanner(message: sheetError) {
                                self.sheetError = nil
                            }
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            FormLabel(title: "通行密钥名称", help: "用于区分不同设备，例如「我的 iPhone」")
                            TextInputBox(placeholder: "我的 iPhone", text: $passkeyName)
                            Text("系统会调用 Face ID / Touch ID 创建通行密钥，私钥保存在设备安全区域或 iCloud 钥匙串，不会发送到服务器。")
                                .font(BlogFont.caption)
                                .foregroundColor(.inkSecondary)
                            Text("若创建失败，请检查：1）站点地址为 HTTPS 域名；2）Xcode 已配置 Associated Domains（webcredentials:你的域名）；3）服务器已部署 AASA 文件并应用通行密钥增量补丁。")
                                .font(BlogFont.caption)
                                .foregroundColor(.inkSecondary)
                        }
                        .card()
                        PrimaryActionButton(
                            title: isRegistering ? "正在创建…" : "创建通行密钥",
                            systemImage: "person.badge.key.fill",
                            isLoading: isRegistering
                        ) {
                            Task { await registerPasskey() }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("添加通行密钥")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { showAddPasskey = false }
                        .frame(minWidth: 44, minHeight: 44)
                        .disabled(isRegistering)
                }
            }
            .interactiveDismissDisabled(isRegistering)
        }
    }

    private func refreshAll() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        await app.refreshSession()
        await loadDashboard()
        await loadWebAuthn()
    }

    private func loadDashboard() async {
        guard let api = app.client else { return }
        do {
            dashboard = try await api.fetchDashboard()
        } catch let error as APIError where error == .cancelled {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadWebAuthn() async {
        guard let api = app.client else { return }
        webAuthnState = .loading
        do {
            let status = try await api.fetchWebAuthnStatus()
            if status.supported {
                webAuthnState = .supported(status.rpID ?? "")
                await loadCredentials()
            } else {
                webAuthnState = .unsupported(status.reason ?? "服务器暂不支持通行密钥。")
            }
        } catch let error as APIError where error.isNotFound {
            webAuthnState = .unsupported("当前后端尚未提供通行密钥接口；请应用后端增量补丁，或继续使用账号密码登录。")
        } catch let error as APIError where error == .cancelled {
            return
        } catch {
            webAuthnState = .unsupported(error.localizedDescription)
        }
    }

    private func loadCredentials() async {
        guard let api = app.client else { return }
        isLoadingCredentials = true
        defer { isLoadingCredentials = false }
        do {
            credentials = try await api.fetchWebAuthnCredentials().items
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func registerPasskey() async {
        guard let api = app.client, !isRegistering else { return }
        let fallbackRPID: String
        if case .supported(let rpID) = webAuthnState, !rpID.isEmpty {
            fallbackRPID = rpID
        } else {
            sheetError = "服务器尚未返回可用的 RP ID"
            return
        }
        sheetError = nil
        isRegistering = true
        defer { isRegistering = false }
        do {
            let options = try await api.webAuthnRegisterOptions()
            let rpID = options.publicKey.rp?.id ?? fallbackRPID
            guard let challenge = Base64URL.decode(options.publicKey.challenge) else {
                throw APIError.server(status: 400, message: "服务器返回的注册参数不完整", needsTOTP: false)
            }
            let userName = options.publicKey.user?.name ?? app.profile?.username ?? "admin"
            let userIDData = options.publicKey.user?.id.flatMap { Base64URL.decode($0) } ?? Data(userName.utf8)
            let registration = try await passkey.register(
                challenge: challenge,
                rpID: rpID,
                userName: userName,
                userID: userIDData
            )
            let name = passkeyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "我的通行密钥"
                : passkeyName.trimmingCharacters(in: .whitespacesAndNewlines)
            _ = try await api.webAuthnRegisterVerify(
                flowID: options.flowID,
                name: name,
                credential: registration.credentialPayload()
            )
            showAddPasskey = false
            passkeyName = ""
            successMessage = "通行密钥已添加"
            await loadCredentials()
        } catch let error as APIError {
            sheetError = error.errorDescription
        } catch let error as PasskeyError {
            sheetError = error.errorDescription
        } catch {
            sheetError = "创建失败：\(error.localizedDescription)\n请确认 Associated Domains 与服务器 AASA 文件已正确配置。"
        }
    }

    private func deleteCredential(_ item: WebAuthnCredentialItem) async {
        guard let api = app.client, !isWorking else { return }
        isWorking = true
        errorMessage = nil
        successMessage = nil
        defer { isWorking = false }
        do {
            try await api.deleteWebAuthnCredential(id: item.id)
            successMessage = "已删除通行密钥「\(item.name)」"
            await loadCredentials()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
