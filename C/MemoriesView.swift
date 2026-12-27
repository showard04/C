import SwiftUI
import UIKit

extension MainTabView {
    var memoriesScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Memories")
                    .font(.system(size: 32, weight: .bold))
                    .tracking(-1)
                    .frame(height: 44, alignment: .leading)

                Text("A collection of the things you've stopped to see.")
                    .font(.system(size: 15))
                    .foregroundStyle(CStyle.secondaryInk)
                    .padding(.top, 8)

                if cloud.isLoading && submissions.isEmpty && cloudMemories.isEmpty {
                    ProgressView("Loading your moments…")
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else if submissions.isEmpty && cloudMemories.isEmpty {
                    Text(Date.now.formatted(.dateTime.month(.wide).year()).uppercased())
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(1)
                        .foregroundStyle(CStyle.secondaryInk)
                        .padding(.top, 28)

                    memoriesEmptyGrid
                        .padding(.top, 12)
                } else {
                    LazyVStack(spacing: 20) {
                        cloudMemoriesList
                        if !submissions.isEmpty { memoriesList }
                    }
                    .padding(.top, 20)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, CStyle.tabBarClearance)
        }
        .scrollIndicators(.hidden)
        .task(id: auth.session?.accessToken) {
            await cloud.refresh(session: await auth.validSession())
        }
        .refreshable { await cloud.refresh(session: await auth.validSession()) }
    }

    private var cloudMemories: [CloudSubmission] {
        cloud.submissions.filter { $0.userID == auth.session?.user.id }
    }

    private var cloudMemoriesList: some View {
        ForEach(cloudMemories) { submission in
            VStack(alignment: .leading, spacing: 12) {
                Text(submission.date, style: .date)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CStyle.secondaryInk)
                Text(submission.item)
                    .font(.system(size: 17, weight: .bold))
                if let image = cloud.photos[submission.id] {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                if !submission.caption.isEmpty {
                    Text(submission.caption)
                        .font(.system(size: 15))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cGlass(radius: 28)
            .task { await cloud.loadPhoto(for: submission, session: await auth.validSession()) }
        }
    }

    private var memoriesEmptyGrid: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
            spacing: 12
        ) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { tab = .today }
            } label: {
                VStack(spacing: 10) {
                    CIconTile(systemName: "plus", size: 52)
                    Text("Your story starts here")
                        .font(.system(size: 15, weight: .bold))
                        .multilineTextAlignment(.center)
                    Text("Capture today's moment")
                        .font(.system(size: 12))
                        .foregroundStyle(CStyle.secondaryInk)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(CStyle.ink)
                .padding(12)
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .buttonStyle(.plain)
            .cGlass(radius: 24, tint: CStyle.accent.opacity(0.35), interactive: true)
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(CStyle.accentDeep, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .allowsHitTesting(false)
            }
            .accessibilityHint("Goes to Today to capture your first moment")

            CGhostTile(tint: Color(red: 0.83, green: 0.95, blue: 0.69).opacity(0.40), height: 300, barWidth: 54, showsAvatar: false)
            CGhostTile(tint: Color(red: 0.72, green: 0.92, blue: 0.80).opacity(0.45), height: 300, barWidth: 48, showsAvatar: false)
            CGhostTile(tint: CStyle.accent.opacity(0.40), height: 300, barWidth: 60, showsAvatar: false)
        }
    }

    private var memoriesList: some View {
        LazyVStack(spacing: 20) {
            ForEach(submissions.reversed()) { submission in
                VStack(alignment: .leading, spacing: 12) {
                    Text(submission.submittedAt, style: .date)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CStyle.secondaryInk)
                    Text(submission.item)
                        .font(.system(size: 17, weight: .bold))
                    if let image = UIImage(contentsOfFile: photoURL(submission.photoFilename).path) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    if let caption = submission.caption, !caption.isEmpty {
                        Text(caption)
                            .font(.system(size: 15))
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cGlass(radius: 28)
            }
        }
    }
}
