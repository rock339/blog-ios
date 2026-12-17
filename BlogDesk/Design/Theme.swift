import SwiftUI
import UIKit

extension Color {
    static let paper = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.082, green: 0.078, blue: 0.071, alpha: 1)
            : UIColor(red: 0.965, green: 0.945, blue: 0.910, alpha: 1)
    })

    static let paperRaised = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.122, green: 0.114, blue: 0.102, alpha: 1)
            : UIColor(red: 0.992, green: 0.980, blue: 0.955, alpha: 1)
    })

    static let ink = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.925, green: 0.906, blue: 0.863, alpha: 1)
            : UIColor(red: 0.125, green: 0.114, blue: 0.098, alpha: 1)
    })

    static let inkSecondary = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.639, green: 0.604, blue: 0.545, alpha: 1)
            : UIColor(red: 0.400, green: 0.365, blue: 0.318, alpha: 1)
    })

    static let hairline = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.235, green: 0.220, blue: 0.196, alpha: 1)
            : UIColor(red: 0.855, green: 0.820, blue: 0.760, alpha: 1)
    })

    static let cinnabar = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.878, green: 0.365, blue: 0.243, alpha: 1)
            : UIColor(red: 0.686, green: 0.263, blue: 0.165, alpha: 1)
    })

    static let moss = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.470, green: 0.655, blue: 0.443, alpha: 1)
            : UIColor(red: 0.243, green: 0.431, blue: 0.290, alpha: 1)
    })

    static let amber = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.847, green: 0.651, blue: 0.302, alpha: 1)
            : UIColor(red: 0.624, green: 0.416, blue: 0.098, alpha: 1)
    })
}

enum BlogFont {
    static let display = Font.system(size: 30, weight: .bold, design: .serif)
    static let title = Font.system(size: 22, weight: .bold, design: .serif)
    static let section = Font.system(size: 17, weight: .semibold, design: .serif)
    static let body = Font.system(size: 15, weight: .regular, design: .default)
    static let small = Font.system(size: 13, weight: .regular, design: .default)
    static let caption = Font.system(size: 12, weight: .medium, design: .default)
    static let mono = Font.system(size: 14, weight: .regular, design: .monospaced)
}

struct PaperBackground: View {
    var body: some View {
        Color.paper.ignoresSafeArea()
    }
}

struct CardModifier: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.paperRaised)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.hairline, lineWidth: 1)
            )
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardModifier(padding: padding))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.cinnabar.opacity(configuration.isPressed ? 0.78 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.paperRaised.opacity(configuration.isPressed ? 0.65 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.hairline, lineWidth: 1)
            )
    }
}

struct DestructiveButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.red)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.red.opacity(configuration.isPressed ? 0.14 : 0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.red.opacity(0.25), lineWidth: 1)
            )
    }
}
