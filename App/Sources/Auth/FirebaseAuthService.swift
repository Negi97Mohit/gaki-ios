import Foundation

/// Talks to the Firebase Auth REST API (Identity Toolkit + Secure Token) so the app needs no Firebase SDK.
/// Same Firebase project, same accounts as GAKI web and desktop.
actor FirebaseAuthService {
    private let config: AppConfig
    private let urlSession: URLSession
    private var session: AuthSession?
    private static let keychainKey = "gaki.auth.session"

    init(config: AppConfig, urlSession: URLSession = .shared) {
        self.config = config
        self.urlSession = urlSession
        if let data = KeychainStore.get(Self.keychainKey) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            self.session = try? decoder.decode(AuthSession.self, from: data)
        }
    }

    // MARK: Session

    func currentSession() -> AuthSession? { session }

    /// A valid ID token, refreshed when it is about to expire. `nil` when signed out.
    func idToken() async throws -> String? {
        guard var current = session else { return nil }
        if current.isExpiringSoon {
            current = try await refresh(current)
        }
        return current.idToken
    }

    func signOut() {
        session = nil
        KeychainStore.remove(Self.keychainKey)
    }

    // MARK: Sign in

    func signIn(email: String, password: String) async throws -> AuthSession {
        let response: SignInResponse = try await post(
            "accounts:signInWithPassword",
            body: PasswordRequest(email: email, password: password, returnSecureToken: true)
        )
        return store(response)
    }

    func signUp(email: String, password: String) async throws -> AuthSession {
        let response: SignInResponse = try await post(
            "accounts:signUp",
            body: PasswordRequest(email: email, password: password, returnSecureToken: true)
        )
        return store(response)
    }

    /// Exchanges a Google or Apple ID token for a Firebase session.
    func signIn(providerID: String, idToken: String, nonce: String?) async throws -> AuthSession {
        var postBody = "id_token=\(Self.formEncode(idToken))&providerId=\(providerID)"
        if let nonce { postBody += "&nonce=\(Self.formEncode(nonce))" }
        let response: IdpResponse = try await post(
            "accounts:signInWithIdp",
            body: IdpRequest(postBody: postBody, requestUri: "http://localhost", returnSecureToken: true, returnIdpCredential: true)
        )
        guard let token = response.idToken,
              let refresh = response.refreshToken,
              let expires = response.expiresIn,
              let localId = response.localId else {
            if response.needConfirmation == true { throw AuthError.accountNeedsLinking }
            throw AuthError.server("Firebase returned an incomplete sign-in response.")
        }
        return store(SignInResponse(
            idToken: token,
            refreshToken: refresh,
            expiresIn: expires,
            localId: localId,
            email: response.email,
            displayName: response.displayName,
            photoUrl: response.photoUrl
        ))
    }

    /// Permanently deletes the Firebase account (the caller removes Firestore data first).
    func deleteAccount() async throws {
        guard let token = try await idToken() else { throw AuthError.notSignedIn }
        let _: EmptyResponse = try await post("accounts:delete", body: IdTokenRequest(idToken: token))
        signOut()
    }

    // MARK: Internals

    private func refresh(_ old: AuthSession) async throws -> AuthSession {
        var request = URLRequest(url: try url(host: "securetoken.googleapis.com", path: "/v1/token"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("grant_type=refresh_token&refresh_token=\(Self.formEncode(old.refreshToken))".utf8)
        let data = try await send(request)
        let decoded = try JSONDecoder().decode(RefreshResponse.self, from: data)
        var updated = old
        updated.idToken = decoded.id_token
        updated.refreshToken = decoded.refresh_token
        updated.expiresAt = Date().addingTimeInterval(TimeInterval(decoded.expires_in) ?? 3600)
        persist(updated)
        return updated
    }

    private func store(_ response: SignInResponse) -> AuthSession {
        let created = AuthSession(
            uid: response.localId,
            email: response.email ?? "",
            displayName: response.displayName,
            photoURL: response.photoUrl,
            idToken: response.idToken,
            refreshToken: response.refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(response.expiresIn) ?? 3600)
        )
        persist(created)
        return created
    }

    private func persist(_ value: AuthSession) {
        session = value
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(value) {
            KeychainStore.set(data, for: Self.keychainKey)
        }
    }

    private func post<Body: Encodable, Response: Decodable>(_ path: String, body: Body) async throws -> Response {
        guard config.isAuthConfigured else { throw AuthError.notConfigured }
        var request = URLRequest(url: try url(host: "identitytoolkit.googleapis.com", path: "/v1/\(path)"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let data = try await send(request)
        return try JSONDecoder().decode(Response.self, from: data)
    }

    private func send(_ request: URLRequest) async throws -> Data {
        do {
            let (data, response) = try await urlSession.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw AuthError.network }
            guard (200..<300).contains(http.statusCode) else {
                if let body = try? JSONDecoder().decode(FirebaseErrorBody.self, from: data),
                   let code = body.error?.message {
                    throw AuthError.from(firebaseCode: code)
                }
                throw AuthError.server("Request failed (\(http.statusCode)).")
            }
            return data
        } catch let error as AuthError {
            throw error
        } catch is URLError {
            throw AuthError.network
        }
    }

    private func url(host: String, path: String) throws -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        components.queryItems = [URLQueryItem(name: "key", value: config.firebaseAPIKey)]
        guard let url = components.url else { throw AuthError.notConfigured }
        return url
    }

    static func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

private struct PasswordRequest: Encodable {
    let email: String
    let password: String
    let returnSecureToken: Bool
}

private struct IdpRequest: Encodable {
    let postBody: String
    let requestUri: String
    let returnSecureToken: Bool
    let returnIdpCredential: Bool
}

private struct IdTokenRequest: Encodable {
    let idToken: String
}

private struct SignInResponse: Decodable {
    let idToken: String
    let refreshToken: String
    let expiresIn: String
    let localId: String
    let email: String?
    let displayName: String?
    let photoUrl: String?
}

private struct IdpResponse: Decodable {
    let idToken: String?
    let refreshToken: String?
    let expiresIn: String?
    let localId: String?
    let email: String?
    let displayName: String?
    let photoUrl: String?
    let needConfirmation: Bool?
}

private struct RefreshResponse: Decodable {
    let id_token: String
    let refresh_token: String
    let expires_in: String
}

private struct EmptyResponse: Decodable {
    init() {}
    init(from decoder: Decoder) throws {}
}

private struct FirebaseErrorBody: Decodable {
    struct Inner: Decodable { let message: String? }
    let error: Inner?
}
