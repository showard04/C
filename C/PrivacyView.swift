import SwiftUI

struct PrivacyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Your moments belong to you.")
                        .font(.system(size: 28, weight: .bold))
                        .tracking(-0.6)

                    privacySection(
                        "What C stores",
                        body: "C stores your account email, username, display name, daily photos and captions, friend connections, blocks, and reports. The app uses Supabase Auth, Postgres, and private photo storage to provide these features."
                    )
                    privacySection(
                        "Who can see your moments",
                        body: "When you save a moment, it is automatically shared with your accepted friends. Your moments are not shown in a public feed. Unfriending or blocking someone removes their access to your moments."
                    )
                    privacySection(
                        "Your controls",
                        body: "You can remove friends, block or unblock accounts, report moments, and delete your account from the app. Deleting your account removes its stored photos and account data."
                    )
                    privacySection(
                        "Older photos on this device",
                        body: "Photos saved in C before cloud accounts were added are assigned to the first account that signs in on this device. They remain on this device and are not uploaded automatically. Deleting that account also removes these older local moments."
                    )
                }
                .padding(22)
            }
            .scrollIndicators(.hidden)
            .background { CBackground() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(CStyle.ink)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .tint(CStyle.ink)
    }

    private func privacySection(_ title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 17, weight: .bold))
            Text(body)
                .font(.system(size: 14))
                .foregroundStyle(CStyle.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .cGlass(radius: 20)
    }
}
