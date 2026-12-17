import SwiftUI

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var groups: [SettingGroup] = []
    @Published var fields: [SettingField] = []
    @Published var values: [String: String] = [:]
    @Published var originalValues: [String: String] = [:]
    @Published var isLoading = false
    @Published var isSaving = false
    @Published var errorMessage: String?
    @Published var successMessage: String?

    var dirtyCount: Int {
        dirtyValues.count
    }

    var dirtyValues: [String: String] {
        var changes: [String: String] = [:]
        for field in fields {
            let current = values[field.key] ?? ""
            let original = originalValues[field.key] ?? field.defaultValue
            if current != original {
                changes[field.key] = current
            }
        }
        return changes
    }

    func load(api: APIClient) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            async let schemaTask = api.fetchSchema()
            async let settingsTask = api.fetchSettings()
            let schema = try await schemaTask
            let settings = try await settingsTask
            groups = schema.groups
            fields = schema.fields
            var merged: [String: String] = [:]
            for field in schema.fields {
                merged[field.key] = settings.values[field.key] ?? field.defaultValue
            }
            values = merged
            originalValues = merged
            errorMessage = nil
        } catch let error as APIError where error == .cancelled {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func save(api: APIClient) async {
        let changes = dirtyValues
        guard !changes.isEmpty, !isSaving else { return }
        isSaving = true
        errorMessage = nil
        successMessage = nil
        defer { isSaving = false }
        do {
            let result = try await api.saveSettings(changes)
            originalValues = values
            successMessage = result.message ?? "设置已保存"
            // 重新拉取以应用主题预设等服务端展开结果；拉取失败不否定保存成功
            do {
                let settings = try await api.fetchSettings()
                var merged: [String: String] = [:]
                for field in fields {
                    merged[field.key] = settings.values[field.key] ?? field.defaultValue
                }
                values = merged
                originalValues = merged
            } catch {
                // 保留已成功的保存状态
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func resetChanges() {
        values = originalValues
        successMessage = nil
        errorMessage = nil
    }
}

struct SettingsView: View {
    @EnvironmentObject private var app: AppSession
    @StateObject private var model = SettingsViewModel()

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(
                            title: "设置",
                            subtitle: model.dirtyCount > 0
                                ? "有 \(model.dirtyCount) 项修改尚未保存"
                                : "站点信息、外观、互动与系统参数"
                        )
                        if let errorMessage = model.errorMessage {
                            ErrorBanner(message: errorMessage) {
                                model.errorMessage = nil
                            }
                        }
                        if let successMessage = model.successMessage {
                            SuccessBanner(message: successMessage)
                        }
                        if model.isLoading && model.groups.isEmpty {
                            LoadingRow(text: "正在读取设置…")
                        } else if model.groups.isEmpty {
                            EmptyStateView(
                                icon: "slider.horizontal.3",
                                title: "没有读取到设置结构",
                                message: "请检查后台路径与后端版本，然后下拉重试。"
                            )
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(model.groups) { group in
                                    NavigationLink(value: group) {
                                        groupRow(group)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
                .refreshable {
                    if let api = app.client {
                        await model.load(api: api)
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: SettingGroup.self) { group in
                SettingGroupView(group: group)
            }
            .safeAreaInset(edge: .bottom) {
                if model.dirtyCount > 0 {
                    SettingsSaveBar()
                }
            }
            .task {
                guard model.groups.isEmpty, let api = app.client else { return }
                await model.load(api: api)
            }
        }
        .environmentObject(model)
    }

    private func groupRow(_ group: SettingGroup) -> some View {
        let count = model.fields.filter { $0.group == group.key }.count
        return HStack(spacing: 14) {
            Image(systemName: settingGroupIcon(group.icon))
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.cinnabar)
                .frame(width: 44, height: 44)
                .background(Color.cinnabar.opacity(0.09))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(group.name)
                    .font(BlogFont.section)
                    .foregroundColor(.ink)
                Text(group.intro)
                    .font(BlogFont.small)
                    .foregroundColor(.inkSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                if groupDirtyCount(group) > 0 {
                    StatusBadge(text: "\(groupDirtyCount(group)) 项修改", color: .cinnabar)
                } else {
                    Text("\(count) 项")
                        .font(BlogFont.caption)
                        .foregroundColor(.inkSecondary)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.inkSecondary)
            }
        }
        .card(padding: 14)
        .contentShape(Rectangle())
    }

    private func groupDirtyCount(_ group: SettingGroup) -> Int {
        model.fields.filter { $0.group == group.key }.reduce(0) { partial, field in
            let current = model.values[field.key] ?? ""
            let original = model.originalValues[field.key] ?? field.defaultValue
            return partial + (current != original ? 1 : 0)
        }
    }
}

struct SettingsSaveBar: View {
    @EnvironmentObject private var app: AppSession
    @EnvironmentObject private var model: SettingsViewModel

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color.hairline).frame(height: 1)
            PrimaryActionButton(
                title: model.isSaving ? "正在保存…" : "保存 \(model.dirtyCount) 项修改",
                systemImage: "checkmark.circle.fill",
                isLoading: model.isSaving
            ) {
                guard let api = app.client else { return }
                Task { await model.save(api: api) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Color.paperRaised)
    }
}
