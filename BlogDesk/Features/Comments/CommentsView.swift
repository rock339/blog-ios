import SwiftUI

struct CommentsView: View {
    @EnvironmentObject private var app: AppSession

    @State private var comments: [BlogComment] = []
    @State private var total = 0
    @State private var page = 1
    @State private var filterStatus = ""
    @State private var searchText = ""
    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var selectedComment: BlogComment?
    @State private var hasLoadedOnce = false

    private let filters: [(String, String)] = [
        ("", "全部"),
        ("pending", "待审核"),
        ("approved", "已通过"),
        ("rejected", "已拒绝")
    ]

    private var queryKey: String {
        "\(filterStatus)|\(searchText)"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(
                            title: "评论",
                            subtitle: total > 0 ? "共 \(total) 条 · 审核、回复与清理" : "还没有评论"
                        )
                        if let errorMessage {
                            ErrorBanner(message: errorMessage) {
                                self.errorMessage = nil
                            }
                        }
                        filterRow
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
                .refreshable {
                    await load(reset: true)
                }
            }
            .navigationTitle("评论")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "搜索作者、内容或邮箱")
            .task(id: queryKey) {
                if hasLoadedOnce {
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    if Task.isCancelled { return }
                }
                hasLoadedOnce = true
                await load(reset: true)
            }
            .sheet(item: $selectedComment, onDismiss: {
                Task { await load(reset: true) }
            }) { comment in
                CommentDetailView(comment: comment)
                    .environmentObject(app)
            }
        }
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(filters, id: \.0) { filter in
                    FilterChip(title: filter.1, isSelected: filterStatus == filter.0) {
                        filterStatus = filter.0
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && comments.isEmpty {
            LoadingRow(text: "正在读取评论…")
        } else if comments.isEmpty {
            EmptyStateView(
                icon: "bubble.left.and.bubble.right",
                title: searchText.isEmpty ? "这里很安静" : "没有匹配的评论",
                message: searchText.isEmpty ? "新评论会出现在这里，可进行审核、回复与删除。" : "换一个关键词或状态筛选试试。"
            )
        } else {
            LazyVStack(spacing: 12) {
                ForEach(comments) { comment in
                    commentCard(comment)
                        .onAppear {
                            if comment.id == comments.last?.id && comments.count < total {
                                Task { await load(reset: false) }
                            }
                        }
                }
                if comments.count < total {
                    SecondaryActionButton(
                        title: "加载更多（\(comments.count)/\(total)）",
                        isLoading: isLoadingMore
                    ) {
                        Task { await load(reset: false) }
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    private func commentCard(_ comment: BlogComment) -> some View {
        Button {
            selectedComment = comment
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Text(comment.author.isEmpty ? "匿名" : comment.author)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.ink)
                        .lineLimit(1)
                    if comment.isOwner {
                        StatusBadge(text: "站长", color: .cinnabar)
                    }
                    if comment.isPicked {
                        StatusBadge(text: "精选", color: .amber)
                    }
                    if comment.isPrivate {
                        StatusBadge(text: "私密", color: .inkSecondary)
                    }
                    if comment.isAI {
                        StatusBadge(text: "AI", color: .moss)
                    }
                    Spacer()
                    StatusBadge(text: comment.statusLabel, color: commentStatusColor(comment.status))
                }
                if let replyTo = comment.replyTo, !replyTo.isEmpty {
                    Text("回复 @\(replyTo)")
                        .font(BlogFont.caption)
                        .foregroundColor(.inkSecondary)
                }
                Text(comment.content)
                    .font(BlogFont.body)
                    .foregroundColor(.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(comment.contextTitle)
                    .font(BlogFont.caption)
                    .foregroundColor(.cinnabar)
                    .lineLimit(1)
                HStack(spacing: 10) {
                    Label(BlogFormat.relative(comment.createdAt), systemImage: "clock")
                    if !comment.ipLocation.isEmpty {
                        Label(comment.ipLocation, systemImage: "mappin.and.ellipse")
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                }
                .font(BlogFont.caption)
                .foregroundColor(.inkSecondary)
            }
            .card(padding: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func load(reset: Bool) async {
        guard let api = app.client else { return }
        if reset {
            isLoading = true
        } else {
            guard !isLoadingMore, comments.count < total else { return }
            isLoadingMore = true
        }
        defer {
            isLoading = false
            isLoadingMore = false
        }
        do {
            let nextPage = reset ? 1 : page + 1
            let response = try await api.fetchComments(page: nextPage, perPage: 20, status: filterStatus, search: searchText)
            if reset {
                comments = response.items
                page = 1
            } else {
                let existing = Set(comments.map(\.id))
                comments.append(contentsOf: response.items.filter { !existing.contains($0.id) })
                page = nextPage
            }
            total = response.total
            errorMessage = nil
        } catch let error as APIError where error == .cancelled {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
