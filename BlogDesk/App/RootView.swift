import SwiftUI

struct RootView: View {
    @EnvironmentObject private var app: AppSession

    var body: some View {
        Group {
            switch app.phase {
            case .checking:
                LaunchCheckView()
            case .loggedOut:
                LoginView()
            case .loggedIn:
                MainTabView()
            }
        }
        .task {
            await app.bootstrap()
        }
    }
}

struct LaunchCheckView: View {
    var body: some View {
        ZStack {
            PaperBackground()
            VStack(spacing: 18) {
                BrandMark(size: 64)
                Text("墨台")
                    .font(BlogFont.display)
                    .foregroundColor(.ink)
                ProgressView()
                    .tint(.cinnabar)
                Text("正在恢复登录会话…")
                    .font(BlogFont.small)
                    .foregroundColor(.inkSecondary)
            }
        }
    }
}
