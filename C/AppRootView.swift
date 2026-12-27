import SwiftUI

struct AppRootView: View {
    @EnvironmentObject private var auth: AuthModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var continuedFromWelcome = false

    var body: some View {
        ZStack {
            CBackground()
            Group {
                if auth.session != nil {
                    MainTabView()
                        .id(auth.session?.user.id)
                        .transition(.opacity)
                } else if continuedFromWelcome {
                    AuthView { continuedFromWelcome = false }
                        .transition(.opacity)
                } else {
                    WelcomeView { continuedFromWelcome = true }
                        .transition(.opacity)
                }
            }
        }
        .foregroundStyle(CStyle.ink)
        .preferredColorScheme(.light)
        .task { await auth.restoreSessionIfNeeded() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await auth.restoreSessionIfNeeded() } }
        }
    }
}
