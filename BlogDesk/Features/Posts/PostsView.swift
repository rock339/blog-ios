import SwiftUI

private struct PostEditorRoute: Identifiable {
    let id = UUID()
    let postID: Int64?
}

struct PostsView: View {
    @EnvironmentObject private var app: AppSession

    @State private var posts: [BlogPost] = []
    @State private var total = 0
    @State private var page = 1
    @State private var filterStatus = ""
    @State private var searchText = ""
    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var editorRoute: PostEditorRoute?
    @State private var pendingDelete: BlogPost?
    @State private var actionPostID: Int64?
    @State private var hasLoadedOnce = false

    private let filters: [(String, String)] = [
        ("", "全部"),
        ("published", "已发布"),
        ("draft", "草稿"),
        ("hidden", "隐藏")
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
                            title: "文章",
                            subtitle: total > 0 ? "共 \(total) 篇 · 随时记录新想法" : "写下第一篇文章"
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
            .navigationTitle("文章")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "搜索标题或正文")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        editorRoute = PostEditorRoute(postID: nil)
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("新建文章")
                }
            }
            .task(id: queryKey) {
                if hasLoadedOnce {
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    if Task.isCancelled { return }
                }
                hasLoadedOnce = true
                await load(reset: true)
            }
            .sheet(item: $editorRoute, onDismiss: {
                Task { await load(reset: true) }
            }) { route in
                PostEditorView(postID: route.postID)
                    .environmentObject(app)
            }
            .confirmationDialog(
                "移入回收站",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("移入回收站", role: .destructive) {
                    if let post = pendingDelete {
                        pendingDelete = nil
                        Task { await deletePost(post) }
                    }
                }
                Button("取消", role: .cancel) {
                    pendingDelete = nil
                }
            } message: {
                Text(pendingDelete.map { "《\($0.title)》将移入回收站，可在网页后台恢复。" } ?? "")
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
        if isLoading && posts.isEmpty {
            LoadingRow(text: "正在读取文章…")
        } else if posts.isEmpty {
            EmptyStateView(
                icon: "doc.text",
                title: searchText.isEmpty ? "还没有文章" : "没有找到匹配的文章",
                message: searchText.isEmpty ? "点击右上角新建文章，支持草稿与 Markdown 预览。" : "换个关键词或切换状态筛选试试。"
            )
        } else {
            LazyVStack(spacing: 12) {
                ForEach(posts) { post in
                    postCard(post)
                        .onAppear {
                            if post.id == posts.last?.id && posts.count < total {
                                Task { await load(reset: false) }
                            }
                        }
                }
                if posts.count < total {
                    SecondaryActionButton(
                        title: "加载更多（\(posts.count)/\(total)）",
                        isLoading: isLoadingMore
                    ) {
                        Task { await load(reset: false) }
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    private func postCard(_ post: BlogPost) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                StatusBadge(text: StatusMeta.postLabel(post.status), color: postStatusColor(post.status))
                if post.featured {
                    StatusBadge(text: "精选", color: .amber)
                }
                if let category = post.categoryName, !category.isEmpty {
                    Text(category)
                        .font(BlogFont.caption)
                        .foregroundColor(.inkSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Menu {
                    Button {
                        editorRoute = PostEditorRoute(postID: post.id)
                    } label: {
                        Label("编辑", systemImage: "pencil")
                    }
                    if post.status != "published" {
                        Button {
                            Task { await batchAction(post, action: "publish") }
                        } label: {
                            Label("发布", systemImage: "checkmark.seal")
                        }
                    }
                    if post.status != "draft" {
                        Button {
                            Task { await batchAction(post, action: "draft") }
                        } label: {
                            Label("转为草稿", systemImage: "square.and.pencil")
                        }
                    }
                    if post.status != "hidden" {
                        Button {
                            Task { await batchAction(post, action: "hidden") }
                        } label: {
                            Label("隐藏", systemImage: "eye.slash")
                        }
                    }
                    Divider()
                    Button(role: .destructive) {
                        pendingDelete = post
                    } label: {
                        Label("移入回收站", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.inkSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("文章操作")
            }

            Button {
                editorRoute = PostEditorRoute(postID: post.id)
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(post.title)
                        .font(BlogFont.section)
                        .foregroundColor(.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                    if !post.excerpt.isEmpty {
                        Text(post.excerpt)
                            .font(BlogFont.small)
                            .foregroundColor(.inkSecondary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                    }
                    if !post.tags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(post.tags, id: \.self) { tag in
                                    TagChip(text: "#\(tag)")
                                }
                            }
                        }
                        .allowsHitTesting(false)
                    }
                    HStack(spacing: 12) {
                        Label(BlogFormat.day(post.createdAt), systemImage: "calendar")
                        Label("\(post.commentCount)", systemImage: "bubble.left")
                        Label("\(post.views)", systemImage: "eye")
                        if actionPostID == post.id {
                            ProgressView().scaleEffect(0.65)
                        }
                    }
                    .font(BlogFont.caption)
                    .foregroundColor(.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .card(padding: 14)
    }

    private func load(reset: Bool) async {
        guard let api = app.client else { return }
        if reset {
            isLoading = true
        } else {
            guard !isLoadingMore, posts.count < total else { return }
            isLoadingMore = true
        }
        defer {
            isLoading = false
            isLoadingMore = false
        }
        do {
            let nextPage = reset ? 1 : page + 1
            let response = try await api.fetchPosts(page: nextPage, perPage: 15, status: filterStatus, search: searchText)
            if reset {
                posts = response.items
                page = 1
            } else {
                let existing = Set(posts.map(\.id))
                posts.append(contentsOf: response.items.filter { !existing.contains($0.id) })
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

    private func batchAction(_ post: BlogPost, action: String) async {
        guard let api = app.client, actionPostID == nil else { return }
        actionPostID = post.id
        defer { actionPostID = nil }
        do {
            try await api.batchPosts(ids: [post.id], action: action)
            await load(reset: true)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deletePost(_ post: BlogPost) async {
        guard let api = app.client else { return }
        do {
            try await api.deletePost(id: post.id)
            await load(reset: true)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
