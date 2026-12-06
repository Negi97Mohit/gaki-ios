import AuthenticationServices
import SwiftUI
import UIKit
import DesignSystem

/// Welcome screen. Google is the primary path (sign-in and sign-up are the same action);
/// email is a quieter secondary path that expands in place.
struct AuthView: View {
    let auth: AuthModel
    var allowGuest = false

    @State private var showEmail = false
    @State private var isSignUp = false
    @State private var email = ""
    @State private var password = ""
    @State private var appleNonce = ""
    @State private var stage = 0
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .largeTitle) private var displaySize: CGFloat = 44

    private enum Field { case email, password }

    private var canSubmit: Bool { !auth.isBusy && !email.trimmed.isEmpty && !password.isEmpty }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    GakiMarkResolve(size: 64)
                        .padding(.top, GakiSpacing.xl * 2)

                    headline
                        .padding(.top, GakiSpacing.xl)

                    Spacer(minLength: GakiSpacing.xl * 2)

                    actions
                        .opacity(stage >= 2 ? 1 : 0)
                        .offset(y: stage >= 2 || reduceMotion ? 0 : 20)
                }
                .padding(.horizontal, GakiSpacing.xl)
                .padding(.bottom, GakiSpacing.xl)
                .frame(minHeight: proxy.size.height, alignment: .topLeading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(GakiColor.background.ignoresSafeArea())
        .animation(reduceMotion ? nil : GakiMotion.spring, value: showEmail)
        .animation(reduceMotion ? nil : GakiMotion.spring, value: isSignUp)
        .sensoryFeedback(.error, trigger: auth.errorMessage) { _, new in new != nil }
        .onChange(of: isSignUp) { _, _ in auth.errorMessage = nil }
        .task { await runIntro() }
    }

    // MARK: Pieces

    private var headline: some View {
        VStack(alignment: .leading, spacing: GakiSpacing.m) {
            Text("Welcome to\nthe house.")
                .font(.system(size: displaySize, weight: .bold))
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            Text("Discover creators with a swipe. One account across web, desktop and iPhone.")
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .opacity(stage >= 1 ? 1 : 0)
        .offset(y: stage >= 1 || reduceMotion ? 0 : 16)
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        VStack(spacing: GakiSpacing.m) {
            if let message = auth.errorMessage {
                errorBlock(message)
            }

            GakiButton(auth.isBusy ? "Please wait…" : "Continue with Google") {
                focus = nil
                Task { await auth.signInWithGoogle() }
            }
            .disabled(auth.isBusy)
            .accessibilityHint("Signs in or creates your GAKI account with Google")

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
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: 52)
                .clipShape(Capsule())
            }

            if showEmail {
                emailForm
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                GakiButton("Use email instead", kind: .quiet) {
                    showEmail = true
                    focus = .email
                }
            }

            if allowGuest {
                GakiButton("Browse without an account", kind: .quiet) { auth.hasChosenGuest = true }
            }
        }
    }

    private var emailForm: some View {
        VStack(spacing: GakiSpacing.m) {
            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focus, equals: .email)
                .submitLabel(.next)
                .onSubmit { focus = .password }
                .gakiField(isFocused: focus == .email)

            SecureField(isSignUp ? "Password (8+ characters)" : "Password", text: $password)
                .textContentType(isSignUp ? .newPassword : .password)
                .focused($focus, equals: .password)
                .submitLabel(.go)
                .onSubmit(submit)
                .gakiField(isFocused: focus == .password)

            GakiButton(auth.isBusy ? "Please wait…" : (isSignUp ? "Create account" : "Log in"), kind: .secondary, action: submit)
                .disabled(!canSubmit)
                .opacity(canSubmit ? 1 : 0.5)

            GakiButton(isSignUp ? "Already have an account? Log in" : "New to GAKI? Create an account", kind: .quiet) {
                isSignUp.toggle()
            }
        }
    }

    private func errorBlock(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: GakiSpacing.xs) {
            Text(message)
                .font(.footnote)
                .foregroundStyle(GakiColor.live)
                .fixedSize(horizontal: false, vertical: true)
            if let detail = auth.diagnostic {
                Text(detail)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Copy details") { UIPasteboard.general.string = detail }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GakiColor.accent)
                    .frame(minHeight: 44, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Error: \(message)")
    }

    // MARK: Behavior

    private func runIntro() async {
        if reduceMotion {
            stage = 2
            return
        }
        try? await Task.sleep(for: .milliseconds(500))
        withAnimation(GakiMotion.gentle) { stage = 1 }
        try? await Task.sleep(for: .milliseconds(250))
        withAnimation(GakiMotion.gentle) { stage = 2 }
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
