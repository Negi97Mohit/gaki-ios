import AuthenticationServices
import SwiftUI
import DesignSystem

struct AuthView: View {
    let auth: AuthModel
    var allowGuest = false

    @State private var isSignUp = false
    @State private var email = ""
    @State private var password = ""
    @State private var appleNonce = ""
    @FocusState private var focus: Field?

    private enum Field { case email, password }

    private var canSubmit: Bool { !auth.isBusy && !email.trimmed.isEmpty && !password.isEmpty }

    var body: some View {
        ScrollView {
            VStack(spacing: GakiSpacing.l) {
                Image("GakiMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 72, height: 72)
                    .padding(.top, 48)
                    .accessibilityHidden(true)
                Text("GAKI")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                Text("House of Video Creation")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Picker("Mode", selection: $isSignUp) {
                    Text("Log in").tag(false)
                    Text("Sign up").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.top, GakiSpacing.m)

                VStack(spacing: GakiSpacing.m) {
                    TextField("Email", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                        .padding(.horizontal, GakiSpacing.l)
                        .padding(.vertical, 14)
                        .background(GakiColor.surface, in: RoundedRectangle(cornerRadius: GakiRadius.m))
                    SecureField(isSignUp ? "Password (8+ characters)" : "Password", text: $password)
                        .textContentType(isSignUp ? .newPassword : .password)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(submit)
                        .padding(.horizontal, GakiSpacing.l)
                        .padding(.vertical, 14)
                        .background(GakiColor.surface, in: RoundedRectangle(cornerRadius: GakiRadius.m))
                }

                if let message = auth.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(GakiColor.live)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel("Error: \(message)")
                }

                GakiButton(auth.isBusy ? "Please wait…" : (isSignUp ? "Create account" : "Log in"), action: submit)
                    .disabled(!canSubmit)
                    .opacity(canSubmit ? 1 : 0.5)

                HStack {
                    Rectangle().frame(height: 1).foregroundStyle(.quaternary)
                    Text("or").font(.footnote).foregroundStyle(.secondary)
                    Rectangle().frame(height: 1).foregroundStyle(.quaternary)
                }

                Button {
                    Task { await auth.signInWithGoogle() }
                } label: {
                    Label("Continue with Google", systemImage: "g.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(GakiColor.surface, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(auth.isBusy)

                if auth.config.appleSignInEnabled {
                    SignInWithAppleButton(
                        isSignUp ? .signUp : .signIn,
                        onRequest: { request in
                            appleNonce = OAuthHelpers.randomString()
                            request.requestedScopes = [.fullName, .email]
                            request.nonce = OAuthHelpers.sha256Hex(appleNonce)
                        },
                        onCompletion: handleApple
                    )
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: 50)
                    .clipShape(Capsule())
                }

                if allowGuest {
                    Button("Continue as guest") { auth.hasChosenGuest = true }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.top, GakiSpacing.s)
                }
            }
            .padding(.horizontal, GakiSpacing.xl)
            .padding(.bottom, GakiSpacing.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(GakiColor.background.ignoresSafeArea())
        .onChange(of: isSignUp) { _, _ in auth.errorMessage = nil }
    }

    private func submit() {
        guard canSubmit else { return }
        focus = nil
        Task {
            if isSignUp {
                await auth.signUp(email: email, password: password)
            } else {
                await auth.signIn(email: email, password: password)
            }
        }
    }

    private func handleApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled {
                auth.reportError("Sign in with Apple failed. Please try again.")
            }
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else {
                auth.reportError("Apple did not return a valid identity token.")
                return
            }
            let nonce = appleNonce
            let name = [credential.fullName?.givenName, credential.fullName?.familyName]
                .compactMap { $0 }
                .joined(separator: " ")
            Task { await auth.signInWithApple(idToken: token, nonce: nonce, fullName: name) }
        }
    }
}
