import SwiftUI
import UIKit

struct AuthView: View {
    @EnvironmentObject private var auth: AuthModel
    let onBack: () -> Void

    @State private var isCreatingAccount = true
    @State private var email = ""
    @State private var password = ""
    @State private var username = ""
    @State private var displayName = ""
    @State private var showingRecovery = false

    private var normalizedUsername: String { username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private var normalizedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSubmit: Bool {
        !auth.isWorking && normalizedEmail.contains("@") && !password.isEmpty &&
        (!isCreatingAccount || password.count >= 8) &&
        (!isCreatingAccount || (normalizedUsername.range(of: "^[a-z0-9_]{3,24}$", options: .regularExpression) != nil &&
                                 (1...40).contains(displayName.trimmingCharacters(in: .whitespacesAndNewlines).count)))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Button(action: onBack) {
                    Label("Back", systemImage: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(CStyle.ink)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 8) {
                    Text(isCreatingAccount ? "Make room to see." : "Welcome back.")
                        .font(.system(size: 32, weight: .bold))
                        .tracking(-0.8)
                    Text(isCreatingAccount ? "Create an account. Your saved moments are shared automatically with accepted friends." : "Sign in to find today's prompt and your friends' moments.")
                        .font(.system(size: 15))
                        .foregroundStyle(CStyle.secondaryInk)
                }

                if !auth.isConfigured {
                    Label {
                        Text("Cloud setup is required before accounts can be used. Add your Supabase settings to C/Secrets.plist; see README.txt.")
                            .font(.system(size: 13))
                    } icon: {
                        Image(systemName: "icloud.slash")
                    }
                    .foregroundStyle(CStyle.secondaryInk)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cGlass(radius: 18)
                }

                VStack(spacing: 14) {
                    if isCreatingAccount {
                        authField("Display name", text: $displayName, capitalization: .words)
                        authField("Username", text: $username, capitalization: .never)
                            .onChange(of: username) { _, value in
                                username = value.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
                            }
                    }
                    authField("Email", text: $email, capitalization: .never, contentType: .emailAddress, keyboard: .emailAddress)
                    SecureField(isCreatingAccount ? "Password (at least 8 characters)" : "Password", text: $password)
                        .textContentType(isCreatingAccount ? .newPassword : .password)
                        .textInputAutocapitalization(.never)
                        .padding(16)
                        .cGlass(radius: 18)
                    if !isCreatingAccount {
                        Button("Forgot password?") { showingRecovery = true }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CStyle.ink)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .disabled(!auth.isConfigured)
                            .opacity(auth.isConfigured ? 1 : 0.55)
                    }

                    if let message = auth.errorMessage {
                        Text(message)
                            .font(.system(size: 13))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let message = auth.infoMessage {
                        Text(message)
                            .font(.system(size: 13))
                            .foregroundStyle(CStyle.secondaryInk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Button {
                        Task {
                            if isCreatingAccount {
                                await auth.createAccount(
                                    email: normalizedEmail,
                                    password: password,
                                    username: normalizedUsername,
                                    displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                                )
                            } else {
                                await auth.signIn(email: normalizedEmail, password: password)
                            }
                        }
                    } label: {
                        HStack(spacing: 10) {
                            if auth.isWorking { ProgressView().tint(CStyle.ink) }
                            Text(isCreatingAccount ? "Create account" : "Sign in")
                        }
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(CStyle.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                    }
                    .buttonStyle(.plain)
                    .cAccentButton()
                    .disabled(!canSubmit || !auth.isConfigured)
                    .opacity(canSubmit && auth.isConfigured ? 1 : 0.55)
                }
                .padding(20)
                .cGlass(radius: 28)

                Button {
                    auth.errorMessage = nil
                    auth.infoMessage = nil
                    withAnimation(.easeInOut(duration: 0.2)) { isCreatingAccount.toggle() }
                } label: {
                    Text(isCreatingAccount ? "Already have an account? Sign in" : "New to C? Create an account")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(CStyle.ink)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 30)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showingRecovery) {
            PasswordRecoveryView(initialEmail: normalizedEmail)
        }
    }

    private func authField(
        _ title: String,
        text: Binding<String>,
        capitalization: TextInputAutocapitalization,
        contentType: UITextContentType? = nil,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        TextField(title, text: text)
            .textContentType(contentType)
            .keyboardType(keyboard)
            .textInputAutocapitalization(capitalization)
            .autocorrectionDisabled()
            .padding(16)
            .cGlass(radius: 18)
    }
}
