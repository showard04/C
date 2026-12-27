import SwiftUI

extension MainTabView {
    var friendsScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Friends")
                        .font(.system(size: 32, weight: .bold))
                        .tracking(-1)
                    Spacer()
                    ShareLink(item: inviteMessage) {
                        Label("Invite", systemImage: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(CStyle.ink)
                            .padding(.horizontal, 16)
                            .frame(height: 42)
                            .cGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                Text("One prompt. Different perspectives.")
                    .font(.system(size: 15))
                    .foregroundStyle(CStyle.secondaryInk)
                    .padding(.top, -12)

                if let prompt = cloud.prompt {
                    VStack(alignment: .leading, spacing: 7) {
                        CEyebrow("Today's prompt")
                        Text(prompt.item)
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cGlass(radius: 20)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Add a friend")
                        .font(.system(size: 16, weight: .bold))
                    HStack(spacing: 10) {
                        TextField("Their exact username", text: $friendUsername)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .cGlass(radius: 16)
                            .onChange(of: friendUsername) { _, value in
                                friendUsername = value.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
                            }
                        Button {
                            Task {
                                await cloud.sendRequest(username: friendUsername, session: await auth.validSession())
                                friendUsername = ""
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(CStyle.ink)
                                .frame(width: 48, height: 48)
                                .cGlassCapsule(tint: CStyle.accentGlass, interactive: true)
                        }
                        .buttonStyle(.plain)
                        .disabled(friendUsername.count < 3 || cloud.isLoading)
                        .accessibilityLabel("Send friend request")
                    }
                    if let message = cloud.infoMessage {
                        Text(message)
                            .font(.system(size: 13))
                            .foregroundStyle(CStyle.secondaryInk)
                    }
                }
                .padding(16)
                .cGlass(radius: 22)

                if !incomingRequests.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Friend requests")
                            .font(.system(size: 19, weight: .bold))
                        ForEach(incomingRequests) { request in
                            requestRow(request)
                        }
                    }
                }

                if !outgoingRequests.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Sent requests")
                            .font(.system(size: 19, weight: .bold))
                        ForEach(outgoingRequests) { request in
                            outgoingRequestRow(request)
                        }
                    }
                }

                if !cloud.friendships.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Your friends")
                            .font(.system(size: 19, weight: .bold))
                        ForEach(cloud.friendships) { friendship in
                            friendRow(friendship)
                        }
                    }
                }

                if !cloud.blocks.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Blocked accounts")
                            .font(.system(size: 19, weight: .bold))
                        ForEach(cloud.blocks) { block in
                            let profile = cloud.profiles[block.blockedID]
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile?.displayName ?? "Blocked account")
                                        .font(.system(size: 14, weight: .semibold))
                                    Text(profile.map { "@\($0.username)" } ?? "")
                                        .font(.system(size: 12))
                                        .foregroundStyle(CStyle.secondaryInk)
                                }
                                Spacer()
                                Button("Unblock") {
                                    Task { await cloud.unblock(block, session: await auth.validSession()) }
                                }
                                .font(.system(size: 13, weight: .semibold))
                                .buttonStyle(.plain)
                            }
                            .padding(12)
                            .cGlass(radius: 18)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Today's moments")
                        .font(.system(size: 19, weight: .bold))
                    if friendMoments.isEmpty {
                        VStack(spacing: 10) {
                            CIconTile(systemName: "person.2", size: 52)
                            Text(cloud.isLoading ? "Loading moments…" : "Your friends' moments will show up here automatically.")
                                .font(.system(size: 14))
                                .foregroundStyle(CStyle.secondaryInk)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        .cGlass(radius: 24)
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(friendMoments) { submission in
                                friendMomentCard(submission)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, CStyle.tabBarClearance)
        }
        .scrollIndicators(.hidden)
        .task(id: auth.session?.accessToken) {
            await cloud.refreshFriendFeed(session: await auth.validSession())
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if !Task.isCancelled {
                    let session = await auth.validSession()
                    if !Task.isCancelled { await cloud.refreshFriendFeed(session: session) }
                }
            }
        }
        .refreshable { await cloud.refreshFriendFeed(session: await auth.validSession()) }
    }

    private var inviteMessage: String { "Come see the world with me on C. My username is @\(auth.session?.user.username ?? "")" }

    private var incomingRequests: [CloudFriendRequest] {
        cloud.friendRequests.filter { $0.requestedBy != auth.session?.user.id }
    }

    private var outgoingRequests: [CloudFriendRequest] {
        cloud.friendRequests.filter { $0.requestedBy == auth.session?.user.id }
    }

    private var friendMoments: [CloudSubmission] {
        cloud.submissions.filter {
            $0.userID != auth.session?.user.id && $0.promptID == cloud.prompt?.id
        }
    }

    private func otherID(in relation: CloudFriendRequest) -> UUID {
        relation.userLow == auth.session?.user.id ? relation.userHigh : relation.userLow
    }

    private func requestRow(_ request: CloudFriendRequest) -> some View {
        let senderID = request.requestedBy
        let sender = cloud.profiles[senderID]
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(sender?.displayName ?? "New friend")
                    .font(.system(size: 15, weight: .semibold))
                Text(sender.map { "@\($0.username)" } ?? "Friend request")
                    .font(.system(size: 12))
                    .foregroundStyle(CStyle.secondaryInk)
            }
            Spacer()
            Button {
                Task { await cloud.respond(to: request, accept: false, session: await auth.validSession()) }
            } label: {
                Image(systemName: "xmark")
                    .frame(width: 36, height: 36)
                    .cGlassCapsule()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Decline friend request")
            Button {
                Task { await cloud.respond(to: request, accept: true, session: await auth.validSession()) }
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 36, height: 36)
                    .cGlassCapsule(tint: CStyle.accentGlass, interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Accept friend request")
        }
        .padding(12)
        .cGlass(radius: 18)
    }

    private func outgoingRequestRow(_ request: CloudFriendRequest) -> some View {
        let recipient = cloud.profiles[otherID(in: request)]
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(recipient?.displayName ?? "Friend request")
                    .font(.system(size: 14, weight: .semibold))
                Text(recipient.map { "@\($0.username) · Waiting for a reply" } ?? "Waiting for a reply")
                    .font(.system(size: 12))
                    .foregroundStyle(CStyle.secondaryInk)
            }
            Spacer()
            Button("Cancel") {
                Task { await cloud.removeFriend(request, session: await auth.validSession()) }
            }
            .font(.system(size: 13, weight: .semibold))
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel friend request")
        }
        .padding(12)
        .cGlass(radius: 18)
    }

    private func friendRow(_ friendship: CloudFriendRequest) -> some View {
        let friend = cloud.profiles[otherID(in: friendship)]
        return HStack {
            CIconTile(systemName: "person.fill", size: 38, iconSize: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(friend?.displayName ?? "C friend")
                    .font(.system(size: 14, weight: .semibold))
                Text(friend.map { "@\($0.username)" } ?? "Connected")
                    .font(.system(size: 12))
                    .foregroundStyle(CStyle.secondaryInk)
            }
            Spacer()
            Menu {
                Button("Remove friend", systemImage: "person.crop.circle.badge.xmark", role: .destructive) {
                    Task { await cloud.removeFriend(friendship, session: await auth.validSession()) }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 36, height: 36)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Friend options")
        }
        .padding(10)
        .cGlass(radius: 18)
    }

    private func friendMomentCard(_ submission: CloudSubmission) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(submission.profile?.displayName ?? cloud.profiles[submission.userID]?.displayName ?? "Friend")
                        .font(.system(size: 15, weight: .bold))
                    Text("@\(submission.profile?.username ?? cloud.profiles[submission.userID]?.username ?? "friend") · \(submission.date.formatted(date: .abbreviated, time: .omitted))")
                        .font(.system(size: 12))
                        .foregroundStyle(CStyle.secondaryInk)
                }
                Spacer()
                Menu {
                    Menu("Report moment", systemImage: "exclamationmark.bubble") {
                        Button("Spam") { Task { await cloud.report(submission, reason: "spam", session: await auth.validSession()) } }
                        Button("Harassment") { Task { await cloud.report(submission, reason: "harassment", session: await auth.validSession()) } }
                        Button("Inappropriate") { Task { await cloud.report(submission, reason: "inappropriate", session: await auth.validSession()) } }
                        Button("Other") { Task { await cloud.report(submission, reason: "other", session: await auth.validSession()) } }
                    }
                    Button("Block account", systemImage: "hand.raised", role: .destructive) {
                        submissionToBlock = submission
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 36, height: 36)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Moment options")
            }
            Text(submission.item)
                .font(.system(size: 16, weight: .semibold))
            if let image = cloud.photos[submission.id] {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else if cloud.loadingPhotoIDs.contains(submission.id) {
                ProgressView().frame(maxWidth: .infinity).padding(30)
            } else {
                Text("Photo couldn't be loaded.")
                    .font(.system(size: 13))
                    .foregroundStyle(CStyle.secondaryInk)
                    .frame(maxWidth: .infinity)
                    .padding(20)
            }
            if !submission.caption.isEmpty {
                Text(submission.caption)
                    .font(.system(size: 15))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cGlass(radius: 24)
        .task { await cloud.loadPhoto(for: submission, session: await auth.validSession()) }
    }
}
