import SwiftUI

private enum PasswordRecoveryStep: Equatable {
    case email, code, password
}

struct PasswordRecoveryView: View {
    @EnvironmentObject private var auth: AuthModel
    @Environment(\.dismiss) private var dismiss

    @State private var step: PasswordRecoveryStep = .email
    @State private var email: String
    @State private var code = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var message: String?

    init(initialEmail: String) {
        _email = State(initialValue: initialEmail)
    }

    private var normalizedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSetPassword: Bool { password.count >= 8 && password == confirmation }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(title)
                        .font(.system(size: 30, weight: .bold))
                        .tracking(-0.7)
                    Text(description)
                        .font(.system(size: 14))
                        .foregroundStyle(CStyle.secondaryInk)

                    VStack(spacing: 12) {
                        switch step {
                        case .email:
                            TextField("Email", text: $email)
                                .keyboardType(.emailAddress)
                                .textContentType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(16)
                                .cGlass(radius: 18)
                            actionButton("Send recovery code", enabled: normalizedEmail.contains("@")) {
                                if await auth.sendPasswordRecovery(email: normalizedEmail) {
                                    step = .code
                                    message = "If this email has an account, a recovery code is on its way."
                                }
                            }
                        case .code:
                            TextField("Recovery code", text: $code)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .textInputAutocapitalization(.never)
                                .padding(16)
                                .cGlass(radius: 18)
                            actionButton("Verify code", enabled: !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                                if await auth.verifyPasswordRecovery(email: normalizedEmail, code: code.trimmingCharacters(in: .whitespacesAndNewlines)) {
                                    step = .password
                                    message = nil
                                }
                            }
                        case .password:
                            SecureField("New password (at least 8 characters)", text: $password)
                                .textContentType(.newPassword)
                                .padding(16)
                                .cGlass(radius: 18)
                            SecureField("Confirm new password", text: $confirmation)
                                .textContentType(.newPassword)
                                .padding(16)
                                .cGlass(radius: 18)
                            if !confirmation.isEmpty && password != confirmation {
                                Text("Passwords don't match.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.red)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            actionButton("Save new password", enabled: canSetPassword) {
                                if await auth.changeRecoveredPassword(password) { dismiss() }
                            }
                        }

                        if let error = auth.errorMessage {
                            Text(error)
                                .font(.system(size: 13))
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if let message {
                            Text(message)
                                .font(.system(size: 13))
                                .foregroundStyle(CStyle.secondaryInk)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(18)
                    .cGlass(radius: 24)

                    if step != .email {
                        Button("Use a different email") {
                            step = .email
                            code = ""
                            password = ""
                            confirmation = ""
                            message = nil
                            auth.errorMessage = nil
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(CStyle.ink)
                    }
                }
                .padding(24)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .background { CBackground() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(CStyle.ink)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .tint(CStyle.ink)
        .onAppear { auth.errorMessage = nil }
    }

    private var title: String {
        switch step {
        case .email: return "Reset your password"
        case .code: return "Check your email"
        case .password: return "Choose a new password"
        }
    }

    private var description: String {
        switch step {
        case .email: return "We'll send a recovery code if an account matches that email."
        case .code: return "Enter the recovery code from the email sent to \(normalizedEmail)."
        case .password: return "Your new password must be at least 8 characters long."
        }
    }

    private func actionButton(_ title: String, enabled: Bool, action: @escaping () async -> Void) -> some View {
        Button {
            Task { await action() }
        } label: {
            HStack {
                if auth.isWorking { ProgressView().tint(CStyle.ink) }
                Text(title)
                    .font(.system(size: 16, weight: .bold))
            }
            .foregroundStyle(CStyle.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
        }
        .buttonStyle(.plain)
        .cAccentButton()
        .disabled(!enabled || auth.isWorking || !auth.isConfigured)
        .opacity(enabled && !auth.isWorking && auth.isConfigured ? 1 : 0.55)
    }
}
