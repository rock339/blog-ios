import SwiftUI

struct BrandMark: View {
    var size: CGFloat = 56
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(Color.ink)
            VStack(alignment: .leading, spacing: size * 0.11) {
                Capsule().fill(Color.paper).frame(width: size * 0.46, height: size * 0.075)
                Capsule().fill(Color.paper).frame(width: size * 0.34, height: size * 0.075)
                Capsule().fill(Color.cinnabar).frame(width: size * 0.22, height: size * 0.075)
            }
            Circle()
                .fill(Color.cinnabar)
                .frame(width: size * 0.17, height: size * 0.17)
                .offset(x: size * 0.23, y: -size * 0.23)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct SectionTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(BlogFont.title)
                .foregroundColor(.ink)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(BlogFont.small)
                    .foregroundColor(.inkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StatusBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(BlogFont.caption)
            .foregroundColor(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }
}

struct TagChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(BlogFont.caption)
            .foregroundColor(.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.paper)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Color.hairline, lineWidth: 1)
            )
    }
}

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? .white : .ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(isSelected ? Color.ink : Color.paperRaised)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(isSelected ? Color.ink : Color.hairline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityValue(isSelected ? "已选中" : "未选中")
    }
}

struct ErrorBanner: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.cinnabar)
            Text(message)
                .font(BlogFont.small)
                .foregroundColor(.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.inkSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭提示")
        }
        .padding(.leading, 12)
        .padding(.vertical, 8)
        .background(Color.cinnabar.opacity(0.09))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.cinnabar.opacity(0.3), lineWidth: 1)
        )
    }
}

struct SuccessBanner: View {
    let message: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.moss)
            Text(message)
                .font(BlogFont.small)
                .foregroundColor(.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.moss.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.moss.opacity(0.3), lineWidth: 1)
        )
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .light))
                .foregroundColor(.inkSecondary)
            Text(title)
                .font(BlogFont.section)
                .foregroundColor(.ink)
            Text(message)
                .font(BlogFont.small)
                .foregroundColor(.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .padding(.horizontal, 24)
    }
}

struct LoadingRow: View {
    var text: String = "加载中…"
    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(text)
                .font(BlogFont.small)
                .foregroundColor(.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

struct FormLabel: View {
    let title: String
    var help: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.ink)
            if let help, !help.isEmpty {
                Text(help)
                    .font(BlogFont.caption)
                    .foregroundColor(.inkSecondary)
            }
        }
    }
}

struct TextInputBox: View {
    let placeholder: String
    @Binding var text: String
    var secure: Bool = false
    var axis: Axis = .horizontal

    var body: some View {
        Group {
            if secure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text, axis: axis)
            }
        }
        .font(BlogFont.body)
        .foregroundColor(.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(minHeight: 46)
        .background(Color.paperRaised)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.hairline, lineWidth: 1)
        )
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    }
}

struct PrimaryActionButton: View {
    let title: String
    var systemImage: String? = nil
    var isLoading: Bool = false
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView().tint(.white)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(disabled || isLoading)
        .opacity(disabled ? 0.55 : 1)
    }
}

struct SecondaryActionButton: View {
    let title: String
    var systemImage: String? = nil
    var isLoading: Bool = false
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(disabled || isLoading)
        .opacity(disabled ? 0.55 : 1)
    }
}

func settingGroupIcon(_ raw: String) -> String {
    switch raw {
    case "globe": return "globe"
    case "file-text": return "doc.text"
    case "palette": return "paintpalette"
    case "message-circle": return "bubble.left.and.bubble.right"
    case "user": return "person.crop.circle"
    case "bell": return "bell"
    case "shield": return "checkerboard.shield"
    default: return "square.grid.2x2"
    }
}

func commentStatusColor(_ status: String) -> Color {
    switch status {
    case "approved": return .moss
    case "pending": return .amber
    case "rejected": return .cinnabar
    default: return .inkSecondary
    }
}

func postStatusColor(_ status: String) -> Color {
    switch status {
    case "published": return .moss
    case "draft": return .amber
    case "hidden": return .inkSecondary
    default: return .inkSecondary
    }
}
