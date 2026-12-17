import SwiftUI

struct PostEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppSession

    let postID: Int64?

    @State private var title = ""
    @State private var slug = ""
    @State private var content = ""
    @State private var excerpt = ""
    @State private var cover = ""
    @State private var tagsText = ""
    @State private var status = "draft"
    @State private var featured = false
    @State private var allowComment = true
    @State private var categoryID: Int64 = 0
    @State private var createdAt = ""

    @State private var categories: [BlogCategory] = []
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var isPreviewLoading = false
    @State private var errorMessage: String?
    @State private var previewHTML: String?
    @State private var showPreview = false

    private let statusOptions: [(value: String, label: String)] = [
        ("draft", "草稿"),
        ("published", "已发布"),
        ("hidden", "隐藏")
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                if isLoading {
                    LoadingRow(text: "正在读取文章…")
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            if let errorMessage {
                                ErrorBanner(message: errorMessage) {
                                    self.errorMessage = nil
                                }
                            }
                            titleCard
                            contentCard
                            metaCard
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 24)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .navigationTitle(postID == nil ? "新建文章" : "编辑文章")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomBar
            }
            .task {
                await bootstrap()
            }
            .sheet(isPresented: $showPreview) {
                NavigationStack {
                    MarkdownPreviewView(html: previewHTML ?? "")
                        .ignoresSafeArea(edges: .bottom)
                        .navigationTitle("Markdown 预览")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("完成") { showPreview = false }
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                        }
                }
            }
        }
    }

    private var titleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("文章标题", text: $title, axis: .vertical)
                .font(BlogFont.title)
                .foregroundColor(.ink)
                .lineLimit(1...4)
                .textInputAutocapitalization(.never)
            Rectangle().fill(Color.hairline).frame(height: 1)
            HStack(spacing: 8) {
                Text("状态")
                    .font(BlogFont.caption)
                    .foregroundColor(.inkSecondary)
                ForEach(statusOptions, id: \.value) { option in
                    FilterChip(title: option.label, isSelected: status == option.value) {
                        status = option.value
                    }
                }
                Spacer()
            }
        }
        .card()
    }

    private var contentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("正文（Markdown）")
                    .font(BlogFont.section)
                    .foregroundColor(.ink)
                Spacer()
                Button {
                    openPreview()
                } label: {
                    HStack(spacing: 5) {
                        if isPreviewLoading {
                            ProgressView().scaleEffect(0.7)
                        } else {
                            Image(systemName: "eye")
                        }
                        Text("预览")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.cinnabar)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isPreviewLoading || content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            ZStack(alignment: .topLeading) {
                if content.isEmpty {
                    Text("在这里用 Markdown 写作…")
                        .font(BlogFont.mono)
                        .foregroundColor(.inkSecondary.opacity(0.65))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 14)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $content)
                    .font(BlogFont.mono)
                    .foregroundColor(.ink)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(minHeight: 320)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .background(Color.paper)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.hairline, lineWidth: 1)
            )
            Text("\(content.count) 字符")
                .font(BlogFont.caption)
                .foregroundColor(.inkSecondary)
        }
        .card()
    }

    private var metaCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            FormLabel(title: "分类")
            Menu {
                Button("未分类") { categoryID = 0 }
                ForEach(categories) { category in
                    Button(category.name) { categoryID = category.id }
                }
            } label: {
                HStack {
                    Text(selectedCategoryName)
                        .font(BlogFont.body)
                        .foregroundColor(.ink)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.inkSecondary)
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .background(Color.paper)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.hairline, lineWidth: 1)
                )
            }

            FormLabel(title: "标签", help: "使用逗号、中文逗号或换行分隔")
            TextInputBox(placeholder: "iOS, 写作", text: $tagsText)

            FormLabel(title: "摘要", help: "留空将由后端自动截取正文")
            TextField("文章摘要", text: $excerpt, axis: .vertical)
                .font(BlogFont.body)
                .foregroundColor(.ink)
                .lineLimit(2...5)
                .padding(12)
                .background(Color.paper)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.hairline, lineWidth: 1)
                )

            FormLabel(title: "封面地址", help: "可填写完整 URL 或 /uploads/... 相对路径")
            TextInputBox(placeholder: "https://… 或 /uploads/…", text: $cover)
                .keyboardType(.URL)

            FormLabel(title: "Slug", help: "留空由标题自动生成，重复时后端自动追加序号")
            TextInputBox(placeholder: "auto-generated-slug", text: $slug)

            Rectangle().fill(Color.hairline).frame(height: 1)

            Toggle(isOn: $featured) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("设为精选")
                        .font(BlogFont.body)
                        .foregroundColor(.ink)
                    Text("在首页与列表中优先展示")
                        .font(BlogFont.caption)
                        .foregroundColor(.inkSecondary)
                }
            }
            .tint(.cinnabar)
            .frame(minHeight: 44)

            Toggle(isOn: $allowComment) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("允许评论")
                        .font(BlogFont.body)
                        .foregroundColor(.ink)
                    Text("关闭后前台不可提交新评论")
                        .font(BlogFont.caption)
                        .foregroundColor(.inkSecondary)
                }
            }
            .tint(.cinnabar)
            .frame(minHeight: 44)
        }
        .card()
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button {
                save(forcedStatus: "draft")
            } label: {
                HStack(spacing: 6) {
                    if isSaving && savingStatus == "draft" {
                        ProgressView()
                    } else {
                        Image(systemName: "square.and.pencil")
                    }
                    Text("存草稿")
                }
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(isSaving)

            Button {
                save(forcedStatus: nil)
            } label: {
                HStack(spacing: 6) {
                    if isSaving && savingStatus != "draft" {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: status == "published" ? "paperplane.fill" : "checkmark.circle.fill")
                    }
                    Text(saveButtonTitle)
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(isSaving)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .background(Color.paperRaised)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.hairline).frame(height: 1)
        }
    }

    @State private var savingStatus: String?

    private var selectedCategoryName: String {
        if categoryID == 0 { return "未分类" }
        return categories.first(where: { $0.id == categoryID })?.name ?? "未分类"
    }

    private var saveButtonTitle: String {
        if status == "published" {
            return postID == nil ? "发布文章" : "更新发布"
        }
        if status == "hidden" {
            return "保存并隐藏"
        }
        return "保存文章"
    }

    private func bootstrap() async {
        guard let api = app.client else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            async let cats = api.fetchCategories()
            if let postID {
                let post = try await api.fetchPost(id: postID)
                apply(post)
                let result = try await cats
                categories = result.items
            } else {
                let result = try await cats
                categories = result.items
            }
        } catch let error as APIError where error == .cancelled {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func apply(_ post: BlogPost) {
        title = post.title
        slug = post.slug
        content = post.content
        excerpt = post.excerpt
        cover = post.cover
        tagsText = post.tags.joined(separator: ", ")
        status = post.status
        featured = post.featured
        allowComment = post.allowComment
        categoryID = post.categoryID
        createdAt = post.createdAt
    }

    private func save(forcedStatus: String?) {
        guard !isSaving, let api = app.client else { return }
        errorMessage = nil
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            errorMessage = "标题不能为空"
            return
        }
        let targetStatus = forcedStatus ?? status
        let payload = PostSaveRequest(
            title: trimmedTitle,
            slug: slug.trimmingCharacters(in: .whitespacesAndNewlines),
            content: content,
            excerpt: excerpt.trimmingCharacters(in: .whitespacesAndNewlines),
            cover: cover.trimmingCharacters(in: .whitespacesAndNewlines),
            tags: parseTags(tagsText),
            status: targetStatus,
            featured: featured,
            allowComment: allowComment,
            categoryID: categoryID,
            createdAt: createdAt
        )
        isSaving = true
        savingStatus = targetStatus
        Task {
            do {
                if let postID {
                    _ = try await api.updatePost(id: postID, payload)
                } else {
                    _ = try await api.createPost(payload)
                }
                isSaving = false
                savingStatus = nil
                dismiss()
            } catch {
                isSaving = false
                savingStatus = nil
                errorMessage = error.localizedDescription
            }
        }
    }

    private func openPreview() {
        guard !isPreviewLoading, let api = app.client else { return }
        errorMessage = nil
        isPreviewLoading = true
        Task {
            do {
                let result = try await api.previewMarkdown(content)
                previewHTML = result.html
                showPreview = true
            } catch {
                errorMessage = error.localizedDescription
            }
            isPreviewLoading = false
        }
    }
}
