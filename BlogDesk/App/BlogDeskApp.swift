import SwiftUI

@main
struct BlogDeskApp: App {
    @StateObject private var session = AppSession()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .tint(.cinnabar)
        }
    }
}
