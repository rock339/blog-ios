import SwiftUI

struct SettingGroupView: View {
    @EnvironmentObject private var model: SettingsViewModel
    let group: SettingGroup

    private var fields: [SettingField] {
        model.fields.filter { $0.group == group.key }
    }

    var body: some View {
        ZStack {
            PaperBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: group.name, subtitle: group.intro)
                    if let errorMessage = model.errorMessage {
                        ErrorBanner(message: errorMessage) {
                            model.errorMessage = nil
                        }
                    }
                    if let successMessage = model.successMessage {
                        SuccessBanner(message: successMessage)
                    }
                    if fields.isEmpty {
                        EmptyStateView(
                            icon: "tray",
                            title: "这个分组暂无设置项",
                            message: "后端未返回该分组下的字段定义。"
                        )
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(fields.enumerated()), id: \.element.key) { index, field in
                                SettingFieldRow(
                                    field: field,
                                    value: binding(for: field.key)
                                )
                                .padding(.vertical, 14)
                                if index < fields.count - 1 {
                                    Rectangle().fill(Color.hairline).frame(height: 1)
                                }
                            }
                        }
                        .card(padding: 16)
                        if model.dirtyCount > 0 {
                            Button {
                                model.resetChanges()
                            } label: {
                                Text("放弃全部未保存修改")
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle(group.name)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if model.dirtyCount > 0 {
                SettingsSaveBar()
            }
        }
    }

    private func binding(for key: String) -> Binding<String> {
        Binding(
            get: { model.values[key] ?? "" },
            set: { newValue in
                model.values[key] = newValue
                model.successMessage = nil
            }
        )
    }
}

struct SettingFieldRow: View {
    let field: SettingField
    @Binding var value: String

    @State private var revealSecret = false

    private var isTruthy: Bool {
        let lower = value.lowercased()
        return value == "1" || lower == "true" || lower == "on"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch field.type {
            case "bool":
                Toggle(isOn: Binding(
                    get: { isTruthy },
                    set: { value = $0 ? "1" : "0" }
                )) {
                    FormLabel(title: field.label, help: field.help)
                }
                .tint(.cinnabar)
                .frame(minHeight: 44)
            case "select":
                FormLabel(title: field.label, help: field.help)
                selectMenu
            case "textarea":
                FormLabel(title: field.label, help: field.help)
                textArea(minHeight: 120, monospaced: true)
            case "json":
                FormLabel(title: field.label, help: field.help)
                textArea(minHeight: 120, monospaced: true)
                if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isValidJSON(value) {
                    Text("JSON 格式无效，请检查括号、引号与逗号")
                        .font(BlogFont.caption)
                        .foregroundColor(.cinnabar)
                }
            case "number":
                FormLabel(title: field.label, help: field.help)
                TextField(field.defaultValue.isEmpty ? "0" : field.defaultValue, text: $value)
                    .font(BlogFont.body)
                    .foregroundColor(.ink)
                    .keyboardType(.numbersAndPunctuation)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 46)
                    .background(Color.paper)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.hairline, lineWidth: 1)
                    )
            case "password":
                FormLabel(title: field.label, help: field.help)
                secretField
            default:
                FormLabel(title: field.label, help: field.help)
                TextInputBox(
                    placeholder: field.defaultValue.isEmpty ? field.label : field.defaultValue,
                    text: $value
                )
            }
        }
    }

    private var selectMenu: some View {
        let options = field.options ?? []
        let selectedLabel = options.first(where: { $0.value == value })?.label ?? (value.isEmpty ? "请选择" : value)
        return Menu {
            ForEach(options, id: \.value) { option in
                Button {
                    value = option.value
                } label: {
                    if option.value == value {
                        Label(option.label, systemImage: "checkmark")
                    } else {
                        Text(option.label)
                    }
                }
            }
        } label: {
            HStack {
                Text(selectedLabel)
                    .font(BlogFont.body)
                    .foregroundColor(.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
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
    }

    private func textArea(minHeight: CGFloat, monospaced: Bool) -> some View {
        TextEditor(text: $value)
            .font(monospaced ? BlogFont.mono : BlogFont.body)
            .foregroundColor(.ink)
            .scrollContentBackground(.hidden)
            .padding(8)
            .frame(minHeight: minHeight)
            .background(Color.paper)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.hairline, lineWidth: 1)
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }

    private var secretField: some View {
        HStack(spacing: 6) {
            Group {
                if revealSecret {
                    TextField(field.label, text: $value)
                } else {
                    SecureField(field.label, text: $value)
                }
            }
            .font(BlogFont.body)
            .foregroundColor(.ink)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            Button {
                revealSecret.toggle()
            } label: {
                Image(systemName: revealSecret ? "eye.slash" : "eye")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.inkSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(revealSecret ? "隐藏内容" : "显示内容")
        }
        .padding(.leading, 12)
        .padding(.trailing, 2)
        .frame(minHeight: 46)
        .background(Color.paper)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.hairline, lineWidth: 1)
        )
    }

    private func isValidJSON(_ text: String) -> Bool {
        guard let data = text.data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) != nil
    }
}
