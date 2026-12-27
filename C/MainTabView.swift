import SwiftUI
import UIKit

enum CTab: String, CaseIterable, Identifiable {
    case today, friends, memories

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "Today"
        case .friends: return "Friends"
        case .memories: return "Memories"
        }
    }

    var icon: String {
        switch self {
        case .today: return "house"
        case .friends: return "person.2"
        case .memories: return "photo.on.rectangle"
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject var auth: AuthModel
    @Environment(\.scenePhase) private var scenePhase
    @StateObject var cloud = CloudModel()
    @State var savedSubmissions = "[]"
    @State var tab: CTab = .today
    @State var showCamera = false
    @State var showPrivacy = false
    @State var photo: UIImage?
    @State var caption = ""
    @State var friendUsername = ""
    @State var capturedPromptID: String?
    @State var error: String?
    @State var showDeleteAccountConfirmation = false
    @State var submissionToBlock: CloudSubmission?

    var submissions: [PhotoSubmission] {
        (try? JSONDecoder().decode([PhotoSubmission].self, from: Data(savedSubmissions.utf8))) ?? []
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .today: todayScreen
                case .friends: friendsScreen
                case .memories: memoriesScreen
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)

            CTabBar(selection: $tab)
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
                .ignoresSafeArea(.keyboard)
        }
        .background { CBackground() }
        .foregroundStyle(CStyle.ink)
        .tint(CStyle.ink)
        .preferredColorScheme(.light)
        .sheet(isPresented: $showCamera) { CameraView(image: $photo) }
        .sheet(isPresented: $showPrivacy) { PrivacyView() }
        .alert("Couldn’t complete that action", isPresented: Binding(
            get: { error != nil || cloud.errorMessage != nil || auth.errorMessage != nil },
            set: { if !$0 { error = nil; cloud.clearError(); auth.errorMessage = nil } }
        )) {
            Button("OK") { error = nil; cloud.clearError(); auth.errorMessage = nil }
        } message: {
            Text(error ?? cloud.errorMessage ?? auth.errorMessage ?? "")
        }
        .confirmationDialog("Delete your account?", isPresented: $showDeleteAccountConfirmation, titleVisibility: .visible) {
            Button("Delete account and all moments", role: .destructive) {
                Task { await auth.deleteAccount() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your profile, friend connections, reports, and saved photos will be permanently deleted.")
        }
        .confirmationDialog("Block this account?", isPresented: Binding(
            get: { submissionToBlock != nil },
            set: { if !$0 { submissionToBlock = nil } }
        ), titleVisibility: .visible) {
            Button("Block account", role: .destructive) {
                if let submissionToBlock {
                    Task { await cloud.block(submissionToBlock, session: await auth.validSession()) }
                }
                submissionToBlock = nil
            }
            Button("Cancel", role: .cancel) { submissionToBlock = nil }
        } message: {
            Text("Their moments will disappear, and they will not be able to find or add you.")
        }
        .task(id: auth.session?.accessToken) {
            await cloud.refresh(session: await auth.validSession())
        }
        .task(id: auth.session?.user.id) {
            guard let userID = auth.session?.user.id else {
                savedSubmissions = "[]"
                return
            }
            let localSubmissions = LocalSubmissionStore.load(for: userID)
            if let data = try? JSONEncoder().encode(localSubmissions) {
                savedSubmissions = String(decoding: data, as: UTF8.self)
            } else {
                savedSubmissions = "[]"
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await cloud.refresh(session: await auth.validSession()) }
            }
        }
    }

    func photoURL(_ filename: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(filename)
    }

    func submit(_ prompt: DailyPrompt) async {
        guard prompt.id == DailyPrompt.current().id,
              capturedPromptID == prompt.id else {
            photo = nil
            caption = ""
            error = "A new daily prompt is available. Capture a new moment for today."
            return
        }
        let alreadySubmitted = submissions.contains(where: { $0.promptID == prompt.id }) ||
            cloud.submissions.contains(where: { $0.userID == auth.session?.user.id && $0.promptID == prompt.id })
        guard !alreadySubmitted, let capturedPhoto = photo else { return }
        if await cloud.saveMoment(image: capturedPhoto, caption: caption, prompt: prompt, session: await auth.validSession()) {
            photo = nil
            caption = ""
        }
    }
}

/// Floating glass tab bar with a pastel-green pill on the selected item.
struct CTabBar: View {
    @Binding var selection: CTab

    var body: some View {
        HStack(spacing: 4) {
            ForEach(CTab.allCases) { tab in
                let selected = selection == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { selection = tab }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 20, weight: .regular))
                        Text(tab.title)
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(selected ? CStyle.ink : CStyle.secondaryInk)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if selected {
                            Capsule()
                                .fill(CStyle.accentGlass)
                                .overlay { Capsule().strokeBorder(.white.opacity(0.75), lineWidth: 1) }
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(6)
        .frame(height: 64)
        .cGlass(radius: 32)
    }
}

#Preview { MainTabView().environmentObject(AuthModel()) }
