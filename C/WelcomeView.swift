import SwiftUI

struct WelcomeView: View {
    let onContinue: () -> Void
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            CBackground()
            VStack(alignment: .leading, spacing: 0) {
                CLogo()
                    .fadeUp(appeared, delay: 0, rise: 0, reduceMotion: reduceMotion)

                Spacer(minLength: 24)

                VStack(alignment: .leading, spacing: 14) {
                    Text("We spend so much of our life walking around looking but never, never never seeing.")
                        .font(.system(size: 30, weight: .bold))
                        .tracking(-0.75)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("— Bob Ross")
                        .font(.system(size: 14, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(CStyle.secondaryInk)
                }
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cGlass(radius: 32)
                .fadeUp(appeared, delay: 0.3, rise: 12, reduceMotion: reduceMotion)

                Button(action: onContinue) {
                    HStack(spacing: 10) {
                        Text("lemme see")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(CStyle.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .cAccentButton()
                .padding(.top, 16)
                .fadeUp(appeared, delay: 0.7, rise: 12, reduceMotion: reduceMotion)

                Spacer(minLength: 24)
            }
            .foregroundStyle(CStyle.ink)
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear { appeared = true }
        }
        .preferredColorScheme(.light)
    }
}

private extension View {
    func fadeUp(_ visible: Bool, delay: Double, rise: CGFloat, reduceMotion: Bool) -> some View {
        opacity(visible ? 1 : 0)
            .offset(y: (visible || reduceMotion) ? 0 : rise)
            .animation(reduceMotion ? nil : .easeOut(duration: 1).delay(delay), value: visible)
    }
}
