import SwiftUI
import UIKit

struct MainTabView: View {
    @EnvironmentObject private var app: AppSession

    init() {
        let paper = UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.122, green: 0.114, blue: 0.102, alpha: 1)
                : UIColor(red: 0.965, green: 0.945, blue: 0.910, alpha: 1)
        }
        let ink = UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.925, green: 0.906, blue: 0.863, alpha: 1)
                : UIColor(red: 0.125, green: 0.114, blue: 0.098, alpha: 1)
        }
        let hairline = UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.235, green: 0.220, blue: 0.196, alpha: 1)
                : UIColor(red: 0.855, green: 0.820, blue: 0.760, alpha: 1)
        }

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = paper
        tabAppearance.shadowColor = hairline
        let itemAppearance = UITabBarItemAppearance()
        itemAppearance.normal.iconColor = ink.withAlphaComponent(0.45)
        itemAppearance.normal.titleTextAttributes = [.foregroundColor: ink.withAlphaComponent(0.55)]
        itemAppearance.selected.iconColor = UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.878, green: 0.365, blue: 0.243, alpha: 1)
                : UIColor(red: 0.686, green: 0.263, blue: 0.165, alpha: 1)
        }
        itemAppearance.selected.titleTextAttributes = [.foregroundColor: itemAppearance.selected.iconColor!]
        tabAppearance.stackedLayoutAppearance = itemAppearance
        tabAppearance.inlineLayoutAppearance = itemAppearance
        tabAppearance.compactInlineLayoutAppearance = itemAppearance
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.082, green: 0.078, blue: 0.071, alpha: 1)
                : UIColor(red: 0.965, green: 0.945, blue: 0.910, alpha: 1)
        }
        navAppearance.shadowColor = hairline
        navAppearance.titleTextAttributes = [.foregroundColor: ink]
        navAppearance.largeTitleTextAttributes = [.foregroundColor: ink]
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
    }

    var body: some View {
        TabView {
            PostsView()
                .tabItem { Label("文章", systemImage: "doc.text") }
            CommentsView()
                .tabItem { Label("评论", systemImage: "bubble.left.and.bubble.right") }
            SettingsView()
                .tabItem { Label("设置", systemImage: "slider.horizontal.3") }
            AccountView()
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
        }
        .tint(.cinnabar)
        .task {
            await app.refreshSession()
        }
    }
}
