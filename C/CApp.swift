import SwiftUI

@main
struct CApp: App {
    @StateObject private var auth = AuthModel()

    var body: some Scene {
        WindowGroup {
            AppRootView()
                .environmentObject(auth)
        }
    }
}
