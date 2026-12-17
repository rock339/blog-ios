import SwiftUI

struct CommentDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppSession

    let comment: BlogComment

    @State private var status: String
    @State private var picked: Bool
    @State private var privateFlag: Bool
    @State private var isWorking = false
    @State private var isSendingReply = false
    @State private var replyText = ""
    @State private var errorMessage: String?
    @State private var successMessage: String?
    @State private var showDeleteConfirm = false

    init(comment: BlogComment) {
        self.comment = comment
        _status = State(initialValue: comment.status)
        _picked = State(initialValue: comment.isPicked)
        _privateFlag = State(initialValue: comment.isPrivate)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let errorMessage {
                            ErrorBanner(message: errorMessage) {
                                self.errorMessage = nil
                            }
                        }
                        if let successMessage {
                            SuccessBanner(message: successMessage)
                        }
                        infoCard
                        moderationCard
                        replyCard
                        dangerCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("评论详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            .confirmationDialog(
                "删除这条评论？",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("删除评论", role: .destructive) {
                    Task { await deleteComment() }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后前台将不再展示该评论，操作会写入后台审计日志。")
            }
        }
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                Text(comment.author.isEmpty ? "匿名" : comment.author)
                    .font(BlogFont.title)
                    .foregroundColor(.ink)
                Spacer()
                StatusBadge(text: statusLabel(status), color: commentStatusColor(status))
            }
            HStack(spacing: 6) {
                if comment.isOwner { StatusBadge(text: "站长", color: .cinnabar) }
                if picked { StatusBadge(text: "精选", color: .amber) }
                if privateFlag { StatusBadge(text: "私密", color: .inkSecondary) }
                if comment.isAI { StatusBadge(text: "AI 评论", color: .moss) }
            }
            Text(comment.content)
                .font(BlogFont.body)
                .foregroundColor(.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle().fill(Color.hairline).frame(height: 1)

            detailRow(label: "所属内容", value: comment.contextTitle)
            if let replyTo = comment.replyTo, !replyTo.isEmpty {
                detailRow(label: "回复对象", value: "@\(replyTo)")
            }
            detailRow(label: "时间", value: BlogFormat.dateTime(comment.createdAt))
            if !comment.email.isEmpty {
                detailRow(label: "邮箱", value: comment.email)
            }
            if !comment.website.isEmpty {
                detailRow(label: "网站", value: comment.website)
            }
            if !comment.ipLocation.isEmpty || !comment.ipText.isEmpty {
                let location = [comment.ipLocation, comment.ipText].filter { !$0.isEmpty }.joined(separator: " · ")
                detailRow(label: "来源", value: location)
            }
            if !comment.uaLable.isEmpty || !comment.userAgent.isEmpty {
                detailRow(label: "设备", value: comment.uaLable.isEmpty ? comment.userAgent : comment.uaLable)
            }
        }
        .card()
    }

    private var moderationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            FormLabel(title: "审核状态", help: "通过后会展示在前台；拒绝仅管理员可见")
            HStack(spacing: 8) {
                moderationButton(title: "通过", target: "approved", color: .moss)
                moderationButton(title: "待审核", target: "pending", color: .amber)
                moderationButton(title: "拒绝", target: "rejected", color: .cinnabar)
            }
            Rectangle().fill(Color.hairline).frame(height: 1)
            Toggle(isOn: Binding(
                get: { picked },
                set: { newValue in
                    Task { await updateFlags(picked: newValue, privateFlag: privateFlag) }
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("设为精选")
                        .font(BlogFont.body)
                        .foregroundColor(.ink)
                    Text("在侧栏与评论区突出显示")
                        .font(BlogFont.caption)
                        .foregroundColor(.inkSecondary)
                }
            }
            .tint(.cinnabar)
            .frame(minHeight: 44)

            Toggle(isOn: Binding(
                get: { privateFlag },
                set: { newValue in
                    Task { await updateFlags(picked: picked, privateFlag: newValue) }
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("设为私密")
                        .font(BlogFont.body)
                        .foregroundColor(.ink)
                    Text("前台不展示，仅后台可见")
                        .font(BlogFont.caption)
                        .foregroundColor(.inkSecondary)
                }
            }
            .tint(.cinnabar)
            .frame(minHeight: 44)
        }
        .card()
        .disabled(isWorking)
    }

    private var replyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormLabel(title: "站长回复", help: "回复创建后自动通过审核并作为站长身份展示")
            ZStack(alignment: .topLeading) {
                if replyText.isEmpty {
                    Text("写下回复内容…")
                        .font(BlogFont.body)
                        .foregroundColor(.inkSecondary.opacity(0.65))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 12)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $replyText)
                    .font(BlogFont.body)
                    .foregroundColor(.ink)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(minHeight: 110)
            }
            .background(Color.paper)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.hairline, lineWidth: 1)
            )
            PrimaryActionButton(
                title: "发送回复",
                systemImage: "paperplane.fill",
                isLoading: isSendingReply,
                disabled: isSendingReply || replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ) {
                Task { await sendReply() }
            }
        }
        .card()
    }

    private var dangerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormLabel(title: "删除评论", help: "软删除，不可在前台恢复")
            Button {
                showDeleteConfirm = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "trash")
                    Text("删除这条评论")
                }
            }
            .buttonStyle(DestructiveButtonStyle())
            .disabled(isWorking)
        }
        .card()
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(BlogFont.caption)
                .foregroundColor(.inkSecondary)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(BlogFont.small)
                .foregroundColor(.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func moderationButton(title: String, target: String, color: Color) -> some View {
        let selected = status == target
        return Button {
            Task { await updateStatus(target) }
        } label: {
            Text(title)
                .font(.system(size: 14, weight: selected ? .semibold : .regular))
                .foregroundColor(selected ? .white : color)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? color : color.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(color.opacity(0.35), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(isWorking)
    }

    private func statusLabel(_ value: String) -> String {
        switch value {
        case "approved": return "已通过"
        case "pending": return "待审核"
        case "rejected": return "已拒绝"
        default: return value
        }
    }

    private func updateStatus(_ target: String) async {
        guard let api = app.client, !isWorking, target != status else { return }
        let previous = status
        status = target
        isWorking = true
        errorMessage = nil
        successMessage = nil
        defer { isWorking = false }
        do {
            try await api.setCommentStatus(id: comment.id, status: target)
            successMessage = "状态已更新为「\(statusLabel(target))」"
        } catch {
            status = previous
            errorMessage = error.localizedDescription
        }
    }

    private func updateFlags(picked newPicked: Bool, privateFlag newPrivate: Bool) async {
        guard let api = app.client, !isWorking else { return }
        isWorking = true
        errorMessage = nil
        successMessage = nil
        defer { isWorking = false }
        do {
            try await api.setCommentFlags(id: comment.id, picked: newPicked, privateFlag: newPrivate)
            picked = newPicked
            privateFlag = newPrivate
            successMessage = "标记已更新"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func sendReply() async {
        guard let api = app.client, !isSendingReply else { return }
        let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isSendingReply = true
        errorMessage = nil
        successMessage = nil
        defer { isSendingReply = false }
        do {
            _ = try await api.replyComment(id: comment.id, content: text)
            replyText = ""
            successMessage = "回复已发布并通过审核"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteComment() async {
        guard let api = app.client, !isWorking else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await api.deleteComment(id: comment.id)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
