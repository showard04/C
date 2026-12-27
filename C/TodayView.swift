import SwiftUI
import UIKit

extension MainTabView {
    var todayScreen: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let localPrompt = DailyPrompt.current(at: context.date)
            let prompt = cloud.prompt?.id == localPrompt.id ? cloud.prompt! : localPrompt
            let submitted = submissions.contains { $0.promptID == prompt.id } ||
                cloud.submittedPromptIDs.contains(prompt.id) ||
                cloud.submissions.contains { $0.userID == auth.session?.user.id && $0.promptID == prompt.id }

            VStack(alignment: .leading, spacing: 0) {
                todayHeader(date: context.date)

                CEyebrow("Today's prompt")
                    .padding(.top, 28)
                Text(prompt.item)
                    .font(.system(size: 32, weight: .bold))
                    .tracking(-0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                Text("Take a moment to see the world around you.")
                    .font(.system(size: 15))
                    .foregroundStyle(CStyle.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                Label("Saved moments are shared with accepted friends.", systemImage: "person.2")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(CStyle.secondaryInk)
                    .padding(.top, 8)

                timerCard(prompt: prompt, now: context.date)
                    .padding(.top, 20)

                captureArea(prompt: prompt, submitted: submitted)
                    .padding(.top, 16)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, CStyle.tabBarClearance)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .onChange(of: prompt.id) { _, _ in
                if cloud.prompt?.id != prompt.id {
                    Task { await cloud.refresh(session: auth.session) }
                }
            }
        }
    }

    // MARK: Header

    func todayHeader(date: Date) -> some View {
        HStack {
            CLogo()
            Spacer()
            Menu {
                if let username = auth.session?.user.username, !username.isEmpty {
                    Text("@\(username)")
                }
                Button("Privacy & data", systemImage: "hand.raised") {
                    showPrivacy = true
                }
                Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    Task { await auth.signOut() }
                }
                Button("Delete account…", systemImage: "person.crop.circle.badge.xmark", role: .destructive) {
                    showDeleteAccountConfirmation = true
                }
            } label: {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(CStyle.ink)
                    .frame(width: 36, height: 32)
                    .cGlassCapsule(interactive: true)
            }
            .accessibilityLabel("Account")
            Text(date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(CStyle.secondaryInk)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .cGlassCapsule()
        }
        .frame(height: 40)
    }

    // MARK: Timer

    func timerCard(prompt: DailyPrompt, now: Date) -> some View {
        let remaining = prompt.deadline.timeIntervalSince(now)
        return VStack(spacing: 10) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "clock")
                        .font(.system(size: 15))
                    Text("Time left to capture")
                        .font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(CStyle.secondaryInk)
                Spacer(minLength: 8)
                Text(prompt.deadline, style: .timer)
                    .font(.system(size: 17, weight: .bold))
                    .monospacedDigit()
            }
            CProgressBar(fraction: remaining / 86_400)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .cGlass(radius: 22)
    }

    // MARK: Capture area

    @ViewBuilder
    func captureArea(prompt: DailyPrompt, submitted: Bool) -> some View {
        if let photo, !submitted {
            reviewCard(prompt: prompt, photo: photo)
        } else if submitted {
            capturedCard
        } else {
            captureButton(prompt: prompt)
        }
    }

    func captureButton(prompt: DailyPrompt) -> some View {
        Button {
            guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                error = "A camera is required. Open the app on an iPhone or iPad with a camera."
                return
            }
            capturedPromptID = prompt.id
            showCamera = true
        } label: {
            ZStack {
                CViewfinderCorners()
                    .stroke(.white.opacity(0.95), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .shadow(color: Color(red: 0.15, green: 0.43, blue: 0.28).opacity(0.35), radius: 1, y: 1)
                VStack(spacing: 12) {
                    CIconTile(systemName: "camera", size: 96, iconSize: 44)
                    Text("Capture moment")
                        .font(.system(size: 18, weight: .bold))
                    Text("Opens your camera")
                        .font(.system(size: 13))
                        .foregroundStyle(CStyle.secondaryInk)
                }
            }
            .foregroundStyle(CStyle.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        }
        .buttonStyle(.plain)
        .cGlass(radius: 32, interactive: true)
        .accessibilityLabel("Capture moment")
        .accessibilityHint("Opens the camera to capture today's moment")
    }

    func reviewCard(prompt: DailyPrompt, photo: UIImage) -> some View {
        VStack(spacing: 12) {
            Image(uiImage: photo)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            TextField("A few words about this moment...", text: $caption, axis: .vertical)
                .lineLimit(1...3)
                .padding(12)
                .cGlass(radius: 18)
                .onChange(of: caption) { _, value in
                    if value.count > 500 { caption = String(value.prefix(500)) }
                }
            Button {
                Task { await submit(prompt) }
            } label: {
                HStack(spacing: 9) {
                    if cloud.isSavingMoment { ProgressView().tint(CStyle.ink) }
                    Text(cloud.isSavingMoment ? "Saving moment…" : "Save moment")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(CStyle.ink)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .cAccentButton()
            .disabled(cloud.isSavingMoment)
            .opacity(cloud.isSavingMoment ? 0.65 : 1)
            Button("Discard photo", role: .destructive) {
                self.photo = nil
                caption = ""
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .cGlass(radius: 32)
    }

    var capturedCard: some View {
        VStack(spacing: 14) {
            CIconTile(systemName: "checkmark", size: 64)
            Text("Moment captured")
                .font(.system(size: 22, weight: .bold))
            Text("A little piece of today, shared with your friends.")
                .font(.system(size: 14))
                .foregroundStyle(CStyle.secondaryInk)
                .multilineTextAlignment(.center)
        }
        .padding(26)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .cGlass(radius: 32)
    }
}
